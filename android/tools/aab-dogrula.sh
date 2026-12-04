#!/bin/bash
# Unposed · imzalı AAB'yi derler ve yayın öncesi denetler. Parola sormaz (keystore.properties'i Gradle okur).
# Kullanım: bash android/tools/aab-dogrula.sh
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME="${JAVA_HOME:-$(/usr/libexec/java_home 2>/dev/null || echo /opt/homebrew/opt/openjdk@17)}"
[ -f keystore.properties ] || { echo "keystore.properties yok: önce bash tools/yukleme-anahtari.sh"; exit 1; }
./gradlew -q clean :app:bundleRelease
AAB=app/build/outputs/bundle/release/app-release.aab
M=app/build/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml
ok=1; bad() { echo "  SORUN: $1"; ok=0; }
echo "Paket: $AAB ($(du -h "$AAB" | cut -f1))"
echo "İmza:"
"$JAVA_HOME/bin/jarsigner" -verify -certs "$AAB" 2>&1 | grep -q "jar verified" || bad "imza doğrulanamadı"
"$JAVA_HOME/bin/jarsigner" -verify -verbose -certs "$AAB" 2>&1 | grep -m1 -o "CN=[^]]*" | sed 's/^/  /'
grep -q 'package="social.revolutions.unposed"' "$M" || bad "paket kimliği social.revolutions.unposed değil"
grep -q 'android:versionCode="1"' "$M" && grep -q 'android:versionName="1.0.0"' "$M" || echo "  Not: sürüm 1.0.0 (1) değil: $(grep -oE 'versionCode="[0-9]+"|versionName="[^"]*"' "$M" | tr '\n' ' ')"
grep -q 'android:targetSdkVersion="36"' "$M" || bad "hedef API 36 değil"
grep -q 'android:debuggable="true"' "$M" && bad "debuggable açık"
# Reklam ölçümü (Eren 2026-12-04): AD_ID izni bilerek var; Play Console'da "Reklam kimliği" beyanı "Evet, analiz/reklam" olmalı.
grep -q 'permission.AD_ID' "$M" || bad "reklam kimliği izni yok (reklam ölçümü için gerekli)"
echo "İzinler:"; grep -oE 'uses-permission[^>]*android:name="[^"]*"' "$M" | grep -oE '"[^"]*"$' | tr -d '"' | sed 's/^/  /'
T="$(mktemp -d)"; unzip -q "$AAB" -d "$T"
grep -rlaE "service_role|sk_live|BEGIN (RSA |EC )?PRIVATE KEY|storePassword|keyPassword|10\.0\.2\.2|Geliştirici girişi" "$T" >/dev/null && bad "pakette gizli anahtar ya da geliştirme kalıntısı var"
rm -rf "$T"
for k in googleWebClientId revenueCatApiKey analyticsUrl supabaseUrl; do
  v="$(grep -E "^$k=" release.properties 2>/dev/null | cut -d= -f2- || true)"; [ -z "$v" ] && echo "  Uyarı: release.properties → $k boş"
done
[ -f app/google-services.json ] || echo "  Uyarı: app/google-services.json yok (bildirimler kapalı derlendi)"
[ $ok = 1 ] && echo "Sonuç: Play'e yüklenebilir." || { echo "Sonuç: yukarıdaki sorunlar giderilmeli."; exit 1; }
