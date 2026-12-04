import java.util.Properties

plugins {
  id("com.android.application")
  id("org.jetbrains.kotlin.android")
  id("org.jetbrains.kotlin.plugin.compose")
  id("org.jetbrains.kotlin.plugin.serialization")
}

// Gizli değerler git'e girmez. İki yerden okunur (önce gelen kazanır):
//   1) Gradle özelliği: -Punposed.supabaseUrl=... ya da ~/.gradle/gradle.properties
//   2) android/release.properties (örnek: release.properties.example)
// İmza: android/keystore.properties (örnek: keystore.properties.example). Dosya yoksa yayın derlemesi imzasız çıkar.
fun loadProps(name: String) = Properties().apply {
  val f = rootProject.file(name)
  if (f.exists()) f.inputStream().use { load(it) }
}
val releaseProps = loadProps("release.properties")
val keystoreProps = loadProps("keystore.properties")
fun secret(key: String): String = (findProperty("unposed.$key") as String?) ?: releaseProps.getProperty(key, "")
// Bildirimler (FCM): Firebase konsolundan indirilen app/google-services.json (git'e girmez).
// Dosya yoksa derleme kırılmaz; bildirimler kapalı derlenir (BuildConfig.PUSH_CONFIGURED = false).
val pushConfigured = file("google-services.json").exists()
if (pushConfigured) apply(plugin = "com.google.gms.google-services")

fun quoted(v: String) = "\"" + v.replace("\\", "\\\\").replace("\"", "\\\"") + "\""

android {
  namespace = "com.omegadijital.unposed"
  // Google Play: yeni uygulama ve güncellemeler Android 16 (API 36) hedeflemeli (31 Ağustos 2026'dan beri).
  compileSdk = 36

  defaultConfig {
    // Paket kimliği kalıcı (Eren, 2 Aralık 2026). Play'de ilk yüklemeyle kilitlenir.
    // Mağaza kimliği iOS ile aynı (Eren kararı 2026-12-03). Kod paket adı (namespace) com.omegadijital.unposed kalır.
    applicationId = "social.revolutions.unposed"
    minSdk = 26
    targetSdk = 36
    versionCode = 1
    versionName = "1.0.0"
    testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    // İki derlemede de aynı kaynaktan; boşken ilgili düğme anlaşılır bir mesaj gösterir.
    buildConfigField("String", "GOOGLE_WEB_CLIENT_ID", quoted(secret("googleWebClientId")))
    buildConfigField("String", "REVENUECAT_API_KEY", quoted(secret("revenueCatApiKey")))
    buildConfigField("boolean", "PUSH_CONFIGURED", pushConfigured.toString())
    // Reklam ölçümü kimlikleri; boşsa sunucudaki app_config (meta_app_id, meta_client_token, tiktok_app_id, tiktok_sdk_token).
    buildConfigField("String", "META_APP_ID", quoted(secret("metaAppId")))
    buildConfigField("String", "META_CLIENT_TOKEN", quoted(secret("metaClientToken")))
    buildConfigField("String", "TIKTOK_APP_ID", quoted(secret("tiktokAppId")))
    buildConfigField("String", "TIKTOK_ACCESS_TOKEN", quoted(secret("tiktokAccessToken")))
    // Apple ile Giriş (Supabase OAuth web akışı) dönüş adresi: unposed://auth-callback
    manifestPlaceholders["authScheme"] = "unposed"
  }

  signingConfigs {
    if (keystoreProps.getProperty("storeFile", "").isNotEmpty()) {
      create("release") {
        storeFile = rootProject.file(keystoreProps.getProperty("storeFile"))
        storePassword = keystoreProps.getProperty("storePassword")
        keyAlias = keystoreProps.getProperty("keyAlias")
        keyPassword = keystoreProps.getProperty("keyPassword")
      }
    }
  }

  buildTypes {
    debug {
      // Hata ayıklama: yerel Supabase (supabase start). 10.0.2.2 emülatörden Mac'in kendisidir.
      // Gerçek cihazda yerel yığına bağlanmak için Mac'in yerel ağ adresini yaz.
      // Anahtar yerel yığının herkesçe bilinen demo anahtarıdır; gizli değildir.
      buildConfigField("String", "SUPABASE_URL", "\"http://10.0.2.2:54321\"")
      buildConfigField(
        "String", "SUPABASE_ANON_KEY",
        "\"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0\""
      )
      // Kullanım analitiği: yerel CMS yığını (cms klasöründe supabase start, port 55321), aynı demo anahtar.
      // Çalışmıyorsa olaylar cihazda kuyrukta bekler. Olaylar env "dev" ile gider.
      buildConfigField("String", "ANALYTICS_URL", quoted((findProperty("unposed.analyticsDebugUrl") as String?) ?: "http://10.0.2.2:55321"))
      buildConfigField(
        "String", "ANALYTICS_KEY",
        "\"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0\""
      )
    }
    release {
      // Bulut proje adresi ve anahtarı release.properties'ten; boşken uygulama "Sunucu ayarı eksik" der.
      buildConfigField("String", "SUPABASE_URL", quoted(secret("supabaseUrl")))
      buildConfigField("String", "SUPABASE_ANON_KEY", quoted(secret("supabaseAnonKey")))
      // CMS (omega-analytics) adresi ve Publishable anahtarı; boşken analitik kapalıdır.
      buildConfigField("String", "ANALYTICS_URL", quoted(secret("analyticsUrl")))
      buildConfigField("String", "ANALYTICS_KEY", quoted(secret("analyticsKey")))
      signingConfigs.findByName("release")?.let { signingConfig = it }
      isMinifyEnabled = true
      proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
    }
  }

  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }
  kotlinOptions { jvmTarget = "17" }
  buildFeatures {
    compose = true
    buildConfig = true
  }
  packaging { resources.excludes += "/META-INF/{AL2.0,LGPL2.1,INDEX.LIST,DEPENDENCIES}" }
}

dependencies {
  val composeBom = platform("androidx.compose:compose-bom:2025.04.00")
  implementation(composeBom)
  implementation("androidx.compose.ui:ui")
  implementation("androidx.compose.foundation:foundation")
  implementation("androidx.compose.material3:material3")
  implementation("androidx.compose.material:material-icons-extended")
  implementation("androidx.compose.ui:ui-tooling-preview")
  debugImplementation("androidx.compose.ui:ui-tooling")

  implementation("androidx.core:core-ktx:1.16.0")
  implementation("androidx.activity:activity-compose:1.10.1")
  implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
  implementation("androidx.lifecycle:lifecycle-process:2.8.7")
  // Bildirimler: yalnız Firebase Cloud Messaging; Firebase Analytics eklenmez.
  implementation(platform("com.google.firebase:firebase-bom:33.7.0"))
  implementation("com.google.firebase:firebase-messaging")
  implementation("androidx.core:core-splashscreen:1.0.1")
  implementation("androidx.biometric:biometric:1.1.0")
  implementation("androidx.fragment:fragment-ktx:1.8.6")
  implementation("androidx.browser:browser:1.8.0")

  // Google ile Giriş: Credential Manager → Supabase signInWith(IDToken)
  implementation("androidx.credentials:credentials:1.5.0")
  implementation("androidx.credentials:credentials-play-services-auth:1.5.0")
  implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")

  // Kredi satın alma: RevenueCat (Play Billing 8.0.0; Play'in 31 Ağustos 2026 şartı)
  implementation("com.revenuecat.purchases:purchases:9.29.1")

  // Sunucu: supabase-kt (iOS'taki supabase-swift ile aynı RPC'ler)
  implementation(platform("io.github.jan-tennert.supabase:bom:3.1.4"))
  implementation("io.github.jan-tennert.supabase:postgrest-kt")
  implementation("io.github.jan-tennert.supabase:auth-kt")
  implementation("io.github.jan-tennert.supabase:storage-kt")
  implementation("io.github.jan-tennert.supabase:realtime-kt")
  implementation("io.ktor:ktor-client-okhttp:3.1.2")
  implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.1")

  // Reklam ölçümü (Eren 2026-12-04): yalnız kullanıcı kayıttan sonraki ekranda "Evet" derse başlatılır.
  implementation("com.facebook.android:facebook-core:19.0.1")
  implementation("com.github.tiktok:tiktok-business-android-sdk:1.7.1")

  // Yalnızca uygulama içi kamera (galeri yok)
  val camerax = "1.4.2"
  implementation("androidx.camera:camera-camera2:$camerax")
  implementation("androidx.camera:camera-lifecycle:$camerax")
  implementation("androidx.camera:camera-view:$camerax")

  testImplementation("junit:junit:4.13.2")
  androidTestImplementation("androidx.test.ext:junit:1.2.1")
  androidTestImplementation("androidx.test:runner:1.6.2")
}
