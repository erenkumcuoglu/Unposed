#!/bin/bash
# Unposed · Google Play yükleme anahtarı (upload key) — tek seferlik.
#
# Ne yapar:
#   1) Parolayı senden gizli olarak bir kez sorar, doğrulamak için bir kez daha ister.
#   2) ~/Keys/unposed-upload.jks dosyasını oluşturur (alias: upload, RSA 4096, 10000 gün).
#   3) android/keystore.properties dosyasını yazar (git'e girmez) ve iki dosyanın iznini 600 yapar.
#   4) Sonunda SHA-1 ve SHA-256 parmak izlerini yazar.
#
# Anahtar zaten varsa hiçbir şeyi değiştirmez, durur.
# Parola ekrana, kayda ya da başka bir dosyaya yazılmaz; yalnız keystore.properties içine girer (derleme için gerekli).
# Çalıştırmak için (Terminal'de):  bash "<repo>/android/tools/yukleme-anahtari.sh"

set -euo pipefail

KEY_DIR="$HOME/Keys"
KEY_FILE="$KEY_DIR/unposed-upload.jks"
ALIAS="upload"
DNAME="CN=Unposed, O=REVOLUTION YAZILIM LTD STI, C=TR"
ANDROID_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROPS="$ANDROID_DIR/keystore.properties"

# keytool: Java 17 (Homebrew) ya da sistemdeki Java.
KEYTOOL=""
for j in "${JAVA_HOME:-}" "$(/usr/libexec/java_home 2>/dev/null || true)" /opt/homebrew/opt/openjdk@17 /usr/local/opt/openjdk@17; do
  if [ -n "$j" ] && [ -x "$j/bin/keytool" ]; then KEYTOOL="$j/bin/keytool"; break; fi
done
[ -z "$KEYTOOL" ] && command -v keytool >/dev/null 2>&1 && KEYTOOL="$(command -v keytool)"
if [ -z "$KEYTOOL" ]; then
  echo "Java bulunamadı (keytool yok). Önce: brew install openjdk@17"; exit 1
fi

if [ -e "$KEY_FILE" ]; then
  echo "Anahtar zaten var: $KEY_FILE"
  echo "Üzerine yazılmadı. Bu anahtar Play'e bağlıysa SAKIN silme. Yeniden üretmek gerekiyorsa önce Claude'a sor."
  exit 1
fi
if [ -e "$PROPS" ]; then
  echo "android/keystore.properties zaten var; üzerine yazılmadı. Claude'a sor."
  exit 1
fi

echo "Unposed yükleme anahtarı oluşturulacak: $KEY_FILE"
echo "Bir parola belirle (en az 12 karakter). Yazarken ekranda görünmez."
while true; do
  read -r -s -p "Parola: " P1; echo
  read -r -s -p "Parola (tekrar): " P2; echo
  if [ "$P1" != "$P2" ]; then echo "İki parola aynı değil, yeniden dene."; continue; fi
  if [ "${#P1}" -lt 12 ]; then echo "En az 12 karakter olsun, yeniden dene."; continue; fi
  if [[ "$P1" == *$'\n'* ]]; then echo "Parolada satır sonu olamaz."; continue; fi
  break
done
unset P2

mkdir -p "$KEY_DIR"; chmod 700 "$KEY_DIR"
umask 077
# Parola komut satırında görünmesin diye ortam değişkeniyle verilir (keytool :env).
export UNPOSED_KS_PASS="$P1"
"$KEYTOOL" -genkeypair -keystore "$KEY_FILE" -storetype PKCS12 -alias "$ALIAS" \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "$DNAME" \
  -storepass:env UNPOSED_KS_PASS -keypass:env UNPOSED_KS_PASS >/dev/null
chmod 600 "$KEY_FILE"

# keystore.properties (Gradle okur). Ters bölü ve iki nokta Properties biçiminde kaçırılır.
esc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/:/\\:/g' -e 's/=/\\=/g'; }
EP="$(esc "$P1")"
{
  echo "# Unposed yükleme anahtarı — tools/yukleme-anahtari.sh yazdı. Git'e girmez."
  echo "storeFile=$(esc "$KEY_FILE")"
  echo "storePassword=$EP"
  echo "keyAlias=$ALIAS"
  echo "keyPassword=$EP"
} > "$PROPS"
chmod 600 "$PROPS"

echo
echo "Hazır."
echo "  Anahtar:  $KEY_FILE"
echo "  Ayar:     $PROPS"
echo
echo "Parmak izleri (Google Cloud'daki Android OAuth istemcisi ve Firebase için):"
"$KEYTOOL" -list -v -keystore "$KEY_FILE" -alias "$ALIAS" -storepass:env UNPOSED_KS_PASS 2>/dev/null | grep -E 'SHA(1|256):' | sed -E 's/^[[:space:]]*/  /'
unset UNPOSED_KS_PASS P1 EP
echo
echo "ÖNEMLİ: Parolayı şimdi parola yöneticine kaydet (ör. 1Password, iCloud Anahtar Zinciri)."
echo "Anahtar dosyasını da ($KEY_FILE) güvenli bir yere yedekle. İkisi kaybolursa Play'den anahtar sıfırlama istemek gerekir."
