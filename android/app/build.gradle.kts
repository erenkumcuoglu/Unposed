plugins {
  id("com.android.application")
  id("org.jetbrains.kotlin.android")
  id("org.jetbrains.kotlin.plugin.compose")
  id("org.jetbrains.kotlin.plugin.serialization")
}

android {
  namespace = "com.omegadijital.unposed"
  compileSdk = 35

  defaultConfig {
    // GEÇİCİ: paket kimliği henüz kesinleşmedi (app-profile.yaml → bundle_ids boş), iOS ile aynı.
    applicationId = "com.omegadijital.unposed"
    minSdk = 26
    targetSdk = 35
    versionCode = 1
    versionName = "0.1.0"
    testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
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
    }
    release {
      // Bulut proje açılınca doldurulur; boşken uygulama "Sunucu ayarı eksik" der.
      buildConfigField("String", "SUPABASE_URL", "\"\"")
      buildConfigField("String", "SUPABASE_ANON_KEY", "\"\"")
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
  implementation("androidx.core:core-splashscreen:1.0.1")
  implementation("androidx.biometric:biometric:1.1.0")
  implementation("androidx.fragment:fragment-ktx:1.8.6")

  // Sunucu: supabase-kt (iOS'taki supabase-swift ile aynı RPC'ler)
  implementation(platform("io.github.jan-tennert.supabase:bom:3.1.4"))
  implementation("io.github.jan-tennert.supabase:postgrest-kt")
  implementation("io.github.jan-tennert.supabase:auth-kt")
  implementation("io.github.jan-tennert.supabase:storage-kt")
  implementation("io.github.jan-tennert.supabase:realtime-kt")
  implementation("io.ktor:ktor-client-okhttp:3.1.2")
  implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.1")

  // Yalnızca uygulama içi kamera (galeri yok)
  val camerax = "1.4.2"
  implementation("androidx.camera:camera-camera2:$camerax")
  implementation("androidx.camera:camera-lifecycle:$camerax")
  implementation("androidx.camera:camera-view:$camerax")

  testImplementation("junit:junit:4.13.2")
  androidTestImplementation("androidx.test.ext:junit:1.2.1")
  androidTestImplementation("androidx.test:runner:1.6.2")
}
