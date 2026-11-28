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

## Geçici olanlar
- **Geliştirici girişi** (`SignInScreen.kt`, `BuildConfig.DEBUG`): yerel Supabase'te anonim oturum. Google girişi bağlanınca silinir.
- **Emülatör örnek karesi** (`FramePipeline.kt` → `SampleFrame`): yalnızca hata ayıklama derlemesinde ve cihazda kamera yoksa. Emülatörün sanal kamerası varsa gerçek CameraX çekimi kullanılır.
- **Şifresiz HTTP** yalnızca hata ayıklama derlemesinde ve yalnızca 10.0.2.2 / 127.0.0.1 için (`src/debug/res/xml/network_security_config.xml`).
- **Paket kimliği** `com.omegadijital.unposed` geçici (iOS ile aynı).
- **Yayın derlemesi** Supabase adresi boş; uygulama "Sunucu ayarı eksik" der. Bulut proje açılınca `release` bloğu doldurulur.
- **Deneme satın alması** (`dev_purchase`): iOS ile aynı; Google Play Billing + RevenueCat (#18) bağlanana kadar.
- **Simge** geçici ("u." vektörü).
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
