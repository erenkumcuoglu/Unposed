# Unposed Android — geliştirme

Kotlin + Jetpack Compose, en düşük Android 8 (minSdk 26), hedef Android 15 (SDK 35). Sunucu: `../supabase` (iOS ile aynı yerel Supabase ve aynı RPC'ler; istemci tablolara yazmaz). Ekranlar, metinler ve renkler iOS uygulamasıyla (`../ios`) birebir.

## Makinede bir kez
Homebrew ile kuruldu (sudo gerekmez):
```bash
brew install openjdk@17
brew install --cask android-commandlinetools
```
SDK `~/Library/Android/sdk` altında: platform-tools, platforms;android-35, build-tools;35.0.0, emulator, system-images;android-35;google_apis;arm64-v8a. Emülatör adı `unposed_pixel` (Pixel 7). Android Studio şart değil; açmak istersen `android/` klasörünü Android Studio'da aç.

## Yerelde çalıştırma
1. Yerel sunucu açık olsun (bkz. `../ios/README.md` adım 2).
2. Emülatörü aç:
   ```bash
   ~/Library/Android/sdk/emulator/emulator -avd unposed_pixel &
   ```
3. Derle ve kur:
   ```bash
   cd android && JAVA_HOME=/opt/homebrew/opt/openjdk@17 ./gradlew installDebug
   ```
4. Emülatörde konum İstanbul:
   ```bash
   ~/Library/Android/sdk/platform-tools/adb emu geo fix 28.98 41.01
   ```
5. Girişte **Geliştirici girişi**ne dokun (yalnızca hata ayıklama derlemesinde var).

Emülatör Mac'e `10.0.2.2` adresinden ulaşır; hata ayıklama derlemesi `http://10.0.2.2:54321`'e bağlanır. Gerçek telefonda denemek için `app/build.gradle.kts` içindeki `SUPABASE_URL`'yi Mac'in yerel ağ adresiyle değiştir.

## Yayın derlemesi (Google Play)
Paket kimliği (applicationId) `social.revolutions.unposed`, iOS paket kimliğiyle aynı (2026-12-03); Play'e yüklendikten sonra değişmez. Google Cloud'daki Android OAuth istemcisi, Firebase'deki Android uygulaması ve RevenueCat'teki Play uygulaması bu kimlikle açılır. Kod içindeki Kotlin paket adı (`namespace`) `com.omegadijital.unposed` olarak kaldı; mağazada görünmez. Hata ayıklama derlemesi de aynı kimliği kullanır (`applicationIdSuffix` yok), yani tek `google-services.json` iki derlemeye de uyar. Hedef API 36 (Android 16; Play'in 31 Ağustos 2026'dan beri şartı), sürüm 1.0.0 (versionCode 1). Yerel kütüphanelerin hepsi 16 KB hizalı.

1. `release.properties.example` dosyasını `release.properties` adıyla kopyala ve doldur: bulut Supabase adresi ve anahtarı, Google web istemci kimliği, RevenueCat Google Play anahtarı, CMS (omega-analytics) adresi ve Publishable anahtarı. Dosya git'e girmez. Aynı değerler `-Punposed.<ad>=…` ile de verilebilir.
2. Yükleme anahtarı tek komutla: `bash tools/yukleme-anahtari.sh`. Parolayı bir kez (ve doğrulama için bir kez daha) sorar, `~/Keys/unposed-upload.jks` (RSA 4096, alias `upload`) ve `keystore.properties` dosyalarını yazar, SHA-1 ve SHA-256'yı basar; anahtar varsa üzerine yazmaz. Elle yapmak istersen: `keystore.properties.example` dosyasını `keystore.properties` adıyla kopyala ve yükleme anahtarının yolunu ve parolalarını yaz. Dosya yoksa paket imzasız çıkar.
3. Derle:
   ```bash
   cd android && JAVA_HOME=/opt/homebrew/opt/openjdk@17 ./gradlew bundleRelease
   ```
   Çıktı: `app/build/outputs/bundle/release/app-release.aab`.

Boş kalan her değer uygulamada anlaşılır bir mesaj verir: sunucu adresi yoksa "Sunucu ayarı eksik", Google web istemci kimliği yoksa "Google ile devam et" düğmesi hiç görünmez (yalnız Apple kalır), RevenueCat anahtarı yoksa fiyatlar "—" görünür ve satın almada "Kredi satışı şu an kapalı. Biraz sonra yeniden dene." çıkar (iOS ile aynı). Geliştirici girişi ve deneme satın alması yayın derlemesinde yoktur.

Giriş: Google, Credential Manager ile alınan kimlik belirteciyle Supabase'e girer. Apple, Supabase'in web akışıyla girer; dönüş adresi `unposed://auth-callback` (Supabase → Auth → URL Configuration → Redirect URLs listesinde olmalı). Kredi: RevenueCat (Play Billing 8.0.0); krediyi sunucu yazar (RevenueCat webhook), uygulama satın almadan sonra bakiyeyi tazeler. Hukuk bağlantıları ve destek adresi tek yerde: `core/Links.kt`.

Bildirimler (FCM): `core/Push.kt`. Firebase konsolundan indirilen `google-services.json` dosyası `android/app/` içine konur (git'e girmez); dosya yoksa derleme kırılmaz, bildirimler kapalı derlenir ve Profil'de Bildirimler satırı görünmez. Yalnız `firebase-messaging` var, Firebase Analytics yok; otomatik başlatma kapalı, belirteç yalnız giriş yapmış ve izin vermiş kullanıcıda üretilir (`register_push`), çıkışta silinir (`unregister_push`). İzin ilk kare paylaşıldıktan sonra bir kez ya da Profil → Bildirimler'den istenir. Kanallar (kimlik = sunucunun `kind` değeri): message "Yeni mesaj", like "Beğeni", match "Eşleşme". Profil → Bildirimler: izin ve üç tercih (`my_push_prefs` / `set_push_prefs`). Dokununca (`ref` = karşı kişi) mesaj ve eşleşme sohbeti, beğeni Erişim'i açar.

Kullanım analitiği: `core/Analytics.kt`, stüdyo CMS'ine (`cms/docs/ingest-sozlesmesi.md`) iOS `OmegaAnalytics` paketiyle aynı kurallarla gönderir: kurulum başına rastgele kimlik, reklam kimliği/IP/cihaz modeli yok, kalıcı kuyruk (en çok 1.000 olay, 7 gün), 100'lük paket; 400/413/422'de paket atılır ve `client_dropped` ile bildirilir, ağ hatası/5xx/401/403/404/408/429'da üstel bekleme ile yeniden denenir. Hata ayıklama derlemesi yerel CMS'e (`http://10.0.2.2:55321`, `env: dev`) gönderir; başka adres için `-Punposed.analyticsDebugUrl=…`. Yayın derlemesinde adres ya da anahtar boşsa analitik kapalıdır. Olaylar: `app_first_opened`, `app_opened {source}`, `user_identified`, `onboarding_step_completed {step, step_name}` (1 intro, 2 sign_in, 3 profile, 4 app_lock, 5 city), `onboarding_completed {duration_sec}`, `paywall_viewed {placement, variant}`, `purchase_started`, `purchase_completed {product_id, price, currency, is_trial}`, `core_action_completed {action: photo_posted}`, `share_tapped {content_type: invite}`. Ülke Play vitrininden (RevenueCat), alfa-3 (`TUR`).

## Geçici olanlar
- **Geliştirici girişi** (`SignInScreen.kt`, `BuildConfig.DEBUG`): yerel Supabase'te anonim oturum. Google girişi bağlanınca silinir.
- **Emülatör örnek karesi** (`FramePipeline.kt` → `SampleFrame`): yalnızca hata ayıklama derlemesinde ve cihazda kamera yoksa. Emülatörün sanal kamerası varsa gerçek CameraX çekimi kullanılır.
- **Şifresiz HTTP** yalnızca hata ayıklama derlemesinde ve yalnızca 10.0.2.2 / 127.0.0.1 için (`src/debug/res/xml/network_security_config.xml`).
- **Yayın ayarları** `release.properties` ve `keystore.properties` doldurulana kadar yayın derlemesi sunucusuz ve imzasız çıkar (yukarıdaki bölüm).
- **Deneme satın alması** (`dev_purchase`): iOS ile aynı; Google Play Billing + RevenueCat (#18) bağlanana kadar.
- **Tanıtım fotoğrafları** Unsplash lisanslı örnek görseller (`licenses/IMAGE_CREDITS.md`), iOS ile aynı.

## Yapı
- `app/` uygulama durumu (`AppModel`), yönlendirme (`RootScreen`), uygulama kilidi (`AppLock`)
- `core/` Supabase istemcisi, RPC çağrıları (`Api`), modeller, gizli depodan imzalı adresle görsel (`MediaStore`)
- `design/` renk, yazı (Bricolage Grotesque, OFL: `licenses/`), buton, çip, alt bar, sayaçlar
- `features/*` ekranlar: onboarding, camera, feed, reach, chats, credits, profile
- `screenshots/` emülatörde koyu temada doğrulanan ekranlar

## iOS'tan farklar (platform gereği)
- Giriş ekranında Google birincil düğme, Apple ikincil.
- Alt bar: iOS'taki cam efekti yerine yarı saydam yükseltilmiş zemin ve ince kenar.
- Ekran kaydında başkalarının kareleri bulanık: Android 15+ (`DETECT_SCREEN_RECORDING`); daha eski sürümlerde sistem bunu bildirmiyor.
- Uygulama kilidi: parmak izi / yüz ya da telefon şifresi (`BiometricPrompt`); açıkken son uygulamalar ekranında içerik gizli (Android 13+).
