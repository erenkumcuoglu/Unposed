# kotlinx.serialization
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.**
-keepclassmembers class com.omegadijital.unposed.** {
    *** Companion;
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.omegadijital.unposed.**$$serializer { *; }
-dontwarn org.slf4j.**
# Credential Manager (Google ile Giriş): Play Services sağlayıcısı yansımayla yüklenir.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
