package com.omegadijital.unposed.app

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.omegadijital.unposed.core.ActivePhoto
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.AppState
import com.omegadijital.unposed.core.Backend
import com.omegadijital.unposed.core.MediaStore
import com.omegadijital.unposed.core.Profile
import com.omegadijital.unposed.core.RemoteConfig
import com.omegadijital.unposed.design.MainTab
import com.omegadijital.unposed.features.onboarding.LocationService
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.status.SessionStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.util.UUID

enum class Phase { Loading, Misconfigured, Splash, SignIn, Setup, AppLockOffer, Location, PickCity, Main }

/** Ödeme duvarının açıldığı bağlam: fayda başına bir sayfa, ilgili sayfada açılır (#19). */
enum class PaywallContext {
  /** "Kredi al": sayfalar kendiliğinden döner. */
  General, Message, Boost, Life, Filter, City, First;
  companion object { val slides = listOf(Message, Boost, Life, Filter, City, First) }
}

data class Toast(val message: String, val actionTitle: String? = null, val action: (() -> Unit)? = null, val id: String = UUID.randomUUID().toString())

val LocalApp = staticCompositionLocalOf<AppModel> { error("AppModel yok") }

/** Uygulamanın tek durum kaynağı: oturum, profil, etkin kare, bakiye ve uzaktan ayarlar. */
class AppModel(context: Context) {
  private val appContext = context.applicationContext
  /** İlk kare paylaşıldıktan sonra bildirim izni bir kez sorulur (RootScreen). */
  var askPushPermission by mutableStateOf(false)
  /** Davet ekranı: Profil kartından ve ödeme ekranından açılır. */
  var inviteOpen by mutableStateOf(false)
  val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
  val location = LocationService(context.applicationContext)
  val lock = AppLock(context.applicationContext)
  /** Kayıt yarım kaldıysa yeni açılışta oturum atılır ve tanıtım baştan gösterilir. */
  private var restartingOnboarding = false

  private var phaseState by mutableStateOf(Phase.Loading)
  /** Ekran akışı. Kayıt adımlarının analitiği geçişlerden çıkarılır (OnboardingAnalytics). */
  var phase: Phase
    get() = phaseState
    set(value) { val old = phaseState; phaseState = value; if (old != value) onboarding.transition(old, value) }
  private val onboarding = com.omegadijital.unposed.core.OnboardingAnalytics(context.applicationContext)
  var state by mutableStateOf<AppState?>(null)
  var toast by mutableStateOf<Toast?>(null)
  var cameraOpen by mutableStateOf(false)
  /** Bir bildirimden sekme değiştirmek için (ör. "Sohbete başla"). */
  var requestedTab by mutableStateOf<MainTab?>(null)
  /** Sunucuyla değişen her şeyde artar; ekranlar buna bakıp yenilenir. */
  var revision by mutableIntStateOf(0)
  /** Sohbetlerde değişiklik (gerçek zamanlı): liste ve rozetler yenilenir. */
  var chatRevision by mutableIntStateOf(0)
  /** Açılacak sohbet (karşı kişinin kimliği). */
  var chatRequest by mutableStateOf<String?>(null)
  /** Ödeme duvarı ve satın alma sonrası kutlama. */
  var paywall by mutableStateOf<PaywallContext?>(null)
  var celebration by mutableStateOf<Int?>(null)

  val profile: Profile? get() = state?.profile
  val activePhoto: ActivePhoto?
    get() = state?.activePhoto?.takeIf { it.expiresAt > System.currentTimeMillis() }
  val config: RemoteConfig get() = state?.config ?: RemoteConfig()

  fun start() {
    if (!Backend.configured) { phase = Phase.Misconfigured; return }
    lock.disableIfUnavailable()
    scope.launch {
      Backend.client.auth.sessionStatus.collect { s ->
        when (s) {
          is SessionStatus.Authenticated -> if (state == null || phase == Phase.Loading || phase == Phase.SignIn) refresh()
          is SessionStatus.NotAuthenticated -> {
            state = null
            phase = if (phase == Phase.Loading || restartingOnboarding) Phase.Splash else Phase.SignIn
            restartingOnboarding = false
          }
          else -> {}
        }
      }
    }
  }

  /** Sunucudaki duruma göre doğru ekrana yönlendirir. */
  suspend fun refresh() {
    try {
      val s = Api.myState()
      // Kayıt tamamlanmadan kapatılan uygulama yeniden açılınca tanıtımdan başlar (iOS ile aynı).
      if (phase == Phase.Loading && s.profile == null) {
        restartingOnboarding = true
        runCatching { Backend.client.auth.signOut() }
        state = null; phase = Phase.Splash
        return
      }
      apply(s)
    } catch (e: Throwable) {
      val err = AppError.from(e)
      if (err.code == "not_authenticated") { signOut(); phase = Phase.SignIn; return }
      show(err.description)
      if (phase == Phase.Loading) phase = Phase.SignIn
    }
  }

  fun apply(s: AppState) {
    state = s
    com.omegadijital.unposed.core.AdMeasurement.update(s.config)
    MediaStore.ownerPrefix = s.profile?.let { it.id.lowercase() + "/" }
    s.profile?.let { p ->
      scope.launch { com.omegadijital.unposed.core.Store.identify(p.id.lowercase()) }
      com.omegadijital.unposed.core.Analytics.identify(p.id.lowercase())
      com.omegadijital.unposed.core.Push.register(appContext)
    }
    revision += 1
    val p = s.profile ?: run { phase = Phase.Setup; return }
    if (!lock.asked && lock.available) { phase = Phase.AppLockOffer; return }
    if (p.homeCity == null) {
      // Konum izni yoksa ya da konumdan il bulunamazsa il kayıtta bir kez elle seçilir (karar d27).
      if (phase != Phase.PickCity) phase = if (location.isDenied) Phase.PickCity else Phase.Location
      return
    }
    if (phase != Phase.Main) phase = Phase.Main
  }

  suspend fun signOut() {
    com.omegadijital.unposed.core.Store.reset()
    com.omegadijital.unposed.core.Analytics.reset()
    com.omegadijital.unposed.core.Push.unregister()
    runCatching { Backend.client.auth.signOut() }
    state = null
    phase = Phase.SignIn
  }

  fun show(message: String?, action: String? = null, perform: (() -> Unit)? = null) {
    if (message == null) return
    toast = Toast(message, action, perform)
  }

  /** Kredili bir işlemi çalıştırır: bakiye yetmezse ödeme duvarını ilgili faydada açar. */
  suspend fun spend(context: PaywallContext, body: suspend () -> AppState): Boolean = try {
    apply(body())
    true
  } catch (e: Throwable) {
    val err = AppError.from(e)
    if (err.code == "insufficient_credits") { paywall = context; refreshQuietly() } else show(err.description)
    false
  }

  fun openChat(user: String) { chatRequest = user }

  /** Ekranı değiştirmeden durumu (bakiye, kota) tazeler. */
  suspend fun refreshQuietly() {
    runCatching { Api.myState() }.getOrNull()?.let { apply(it) }
  }

  /** Konum izni varsa şehri sunucuya bildirir. Şehir değişirse kare de yeni şehrin akışına taşınır (sunucuda). */
  suspend fun updateCity(announce: Boolean) {
    val fix = location.currentCity()
    val s = Api.setLocation(fix.latitude, fix.longitude, fix.area)
    val before = profile?.homeCity
    apply(s)
    val c = s.profile?.homeCity
    if (c != null && (announce || (before != null && before != c))) show("Şehrin ${c.name} olarak ayarlandı.")
  }
}
