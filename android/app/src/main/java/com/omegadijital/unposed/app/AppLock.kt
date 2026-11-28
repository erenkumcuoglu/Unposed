package com.omegadijital.unposed.app

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import java.lang.ref.WeakReference
import java.util.Locale
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * İsteğe bağlı uygulama kilidi (parmak izi / yüz, yoksa telefon şifresi). iOS AppLock'un karşılığı.
 * Ayar cihazda tutulur; açıksa uygulama her açılışta ve arka plandan dönüşte kilitlenir.
 * Açıkken son uygulamalar ekranında içerik görünmez (Android 13+); ekran görüntüsü engellenmez (iOS ile aynı).
 */
class AppLock(context: Context) {
  private val app = context.applicationContext
  private val prefs = app.getSharedPreferences("unposed", Context.MODE_PRIVATE)
  private var activity: WeakReference<FragmentActivity>? = null
  private var authenticating = false

  var enabled by mutableStateOf(prefs.getBoolean("applock.enabled", false)); private set
  /** İlk açılışta bir kez sorulur. */
  var asked by mutableStateOf(prefs.getBoolean("applock.asked", false))
    private set
  var locked by mutableStateOf(prefs.getBoolean("applock.enabled", false)); private set

  fun markAsked() { asked = true; prefs.edit().putBoolean("applock.asked", true).apply() }

  private val authenticators = BIOMETRIC_WEAK or DEVICE_CREDENTIAL

  /** Cihazda kilit kullanılabilir mi (biyometri ya da en azından ekran kilidi)? */
  val available: Boolean
    get() = if (Build.VERSION.SDK_INT >= 30) BiometricManager.from(app).canAuthenticate(authenticators) == BiometricManager.BIOMETRIC_SUCCESS
    else BiometricManager.from(app).canAuthenticate(BIOMETRIC_WEAK) == BiometricManager.BIOMETRIC_SUCCESS ||
      (app.getSystemService(Context.KEYGUARD_SERVICE) as android.app.KeyguardManager).isDeviceSecure

  private val hasBiometric get() = BiometricManager.from(app).canAuthenticate(BIOMETRIC_WEAK) == BiometricManager.BIOMETRIC_SUCCESS

  /** "parmak izi", "yüz tanıma" ya da "telefon şifresi". */
  val methodName: String
    get() {
      if (!hasBiometric) return "telefon şifresi"
      val pm = app.packageManager
      return when {
        pm.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT) -> "parmak izi"
        Build.VERSION.SDK_INT >= 29 && pm.hasSystemFeature(PackageManager.FEATURE_FACE) -> "yüz tanıma"
        else -> "parmak izi"
      }
    }

  val methodTitle: String get() = methodName.replaceFirstChar { it.titlecase(Locale("tr", "TR")) }

  fun attach(a: FragmentActivity) { activity = WeakReference(a); applyRecents() }

  /** Kimlik doğrulama; başarılıysa true. */
  suspend fun authenticate(title: String = "Unposed'un kilidini aç"): Boolean {
    val a = activity?.get() ?: return false
    if (authenticating) return false
    authenticating = true
    return try {
      suspendCancellableCoroutine { cont ->
        val prompt = BiometricPrompt(a, ContextCompat.getMainExecutor(a), object : BiometricPrompt.AuthenticationCallback() {
          override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) { if (cont.isActive) cont.resume(true) }
          override fun onAuthenticationError(code: Int, msg: CharSequence) { if (cont.isActive) cont.resume(false) }
        })
        val info = BiometricPrompt.PromptInfo.Builder().setTitle(title).apply {
          if (Build.VERSION.SDK_INT >= 30) setAllowedAuthenticators(authenticators)
          else { @Suppress("DEPRECATION") setDeviceCredentialAllowed(true) }
        }.build()
        prompt.authenticate(info)
        cont.invokeOnCancellation { prompt.cancelAuthentication() }
      }
    } finally { authenticating = false }
  }

  /** Açmak ve kapatmak kimlik doğrulama ister (telefonu eline alan biri kilidi kapatamasın). */
  suspend fun setEnabled(on: Boolean): Boolean {
    if (on == enabled) return true
    val ok = authenticate(if (on) "Uygulama kilidini aç" else "Uygulama kilidini kapat")
    if (ok) {
      enabled = on; locked = false; markAsked()
      prefs.edit().putBoolean("applock.enabled", on).apply()
      applyRecents()
    }
    return ok
  }

  /** Arka plandan her dönüşte bir kez kendiliğinden sorulur; iptal edilirse kilit ekranında kalınır. */
  private var autoPrompt = enabled

  /** Arka plana geçince kilitlenir. Sistem şifre ekranı da uygulamayı durdurur; o sırada sayılmaz. */
  fun onStop() { if (enabled && !authenticating) { locked = true; autoPrompt = true } }

  fun consumeAutoPrompt(): Boolean { disableIfUnavailable(); return (autoPrompt && enabled && locked).also { autoPrompt = false } }

  /** Telefonun ekran kilidi kaldırıldıysa doğrulama imkânsızdır; kullanıcı dışarıda kalmasın diye kilit kapanır. */
  fun disableIfUnavailable() {
    if (enabled && !available) {
      enabled = false; locked = false
      prefs.edit().putBoolean("applock.enabled", false).apply()
      applyRecents()
    }
  }

  suspend fun unlock() {
    if (!enabled || !locked) return
    if (authenticate()) locked = false
  }

  private fun applyRecents() {
    if (Build.VERSION.SDK_INT >= 33) activity?.get()?.setRecentsScreenshotEnabled(!enabled)
  }
}
