package com.omegadijital.unposed.core

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.facebook.FacebookSdk
import com.facebook.appevents.AppEventsConstants
import com.facebook.appevents.AppEventsLogger
import com.omegadijital.unposed.BuildConfig
import com.tiktok.TikTokBusinessSdk
import com.tiktok.appevents.base.TTBaseEvent
import java.math.BigDecimal
import java.util.Currency
import kotlinx.coroutines.launch

/**
 * Reklam ölçümü (Eren, 2026-12-04): Meta ve TikTok. iOS AdMeasurement ile aynı tasarım; rıza önce:
 * - SDK'lar yalnız kullanıcı kayıttan sonraki ekranda "Evet" derse başlatılır. Android'de sistem penceresi olmadığından
 *   reddetme seçeneği o ekrandadır ("Hayır"); reddedilirse hiç başlatılmaz.
 * - Manifest'te Meta'nın otomatik başlatması, otomatik olayları ve reklam kimliği toplaması kapalı; açılıştaki başlatıcı
 *   (FacebookInitProvider) kaldırıldı. TikTok'un otomatik olayları kapalı.
 * - Gönderilen olaylar: uygulama açılışı, kayıt tamamlandı, ilk kare, satın alma (tutar ve para birimi).
 *   Kare içeriği, mesaj, konum, ad, e-posta gönderilmez.
 * - Profil → "Reklam ölçümü": açarken aynı tam metin ve rıza ekranı gösterilir; kapatma tek dokunuş. Kapatınca olay
 *   gönderimi durur, TikTok SDK'sı kapatılır; bir sonraki açılışta SDK'lar hiç başlatılmaz.
 * - Her verme ve geri alma sunucuya yazılır (public.ad_consent, metin sürümüyle); bağlantı yoksa sonra yeniden denenir.
 * Kimlikler release.properties'te (metaAppId, metaClientToken, tiktokAppId, tiktokAccessToken); derlemedeki boşsa
 * sunucudaki app_config (meta_app_id, meta_client_token, tiktok_app_id, tiktok_sdk_token). İkisi de boşsa hiçbir şey yapılmaz.
 */
object AdMeasurement {
  enum class Consent { Granted, Denied }

  private const val CONSENT = "ads.consent"
  private const val PENDING_REGISTRATION = "ads.pendingRegistration"
  private const val FIRST_PHOTO = "ads.firstPhotoSent"
  private const val PENDING_RECORD = "ads.pendingRecord"
  /** Rıza metninin sürümü (legal/tr/acik-riza-metinleri.md → "Reklam ölçümü"); iOS ile aynı. */
  const val TEXT_VERSION = "2026-12-04"
  private val io = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.IO)

  private lateinit var app: Application
  private lateinit var prefs: SharedPreferences
  private var remote = RemoteConfig()
  private var started = false

  /** Ekranlar buna bakar (Compose durumu). */
  var consent by mutableStateOf<Consent?>(null)
    private set
  var configured by mutableStateOf(false)
    private set
  /** Profil'den açılırken rıza ekranı yeniden gösterilir. */
  var asking by mutableStateOf(false)
    private set

  fun ask() { if (configured) asking = true }
  fun cancelAsk() { asking = false }

  fun init(application: Application) {
    app = application
    prefs = application.getSharedPreferences("unposed", Context.MODE_PRIVATE)
    consent = prefs.getString(CONSENT, null)?.let { runCatching { Consent.valueOf(it) }.getOrNull() }
    configured = metaReady || tiktokReady
    resume()
  }

  /** AppModel.apply her durumda çağırır: sunucudaki değerler gelince ölçüm açılabilir. */
  fun update(config: RemoteConfig) {
    remote = config
    val was = configured
    configured = metaReady || tiktokReady
    if (!was && configured) resume()
    flushRecord()
  }

  private fun pick(build: String, key: String) = build.ifBlank { null } ?: remote.string(key)?.ifBlank { null }
  private val metaAppId get() = pick(BuildConfig.META_APP_ID, "meta_app_id")
  private val metaClientToken get() = pick(BuildConfig.META_CLIENT_TOKEN, "meta_client_token")
  private val tiktokAppId get() = pick(BuildConfig.TIKTOK_APP_ID, "tiktok_app_id")
  private val tiktokToken get() = pick(BuildConfig.TIKTOK_ACCESS_TOKEN, "tiktok_sdk_token")
  private val metaReady get() = metaAppId != null && metaClientToken != null
  private val tiktokReady get() = tiktokAppId != null && tiktokToken != null

  val enabled: Boolean get() = consent == Consent.Granted

  /** Kayıt bittikten sonra bir kez: rıza ekranı gösterilmeli mi? */
  val shouldAsk: Boolean get() = configured && consent == null

  private fun resume() {
    if (configured && consent == Consent.Granted) start()
  }

  /** Rıza ekranı ("Evet" / "Hayır") ve Profil → Reklam ölçümü. */
  fun setEnabled(on: Boolean) {
    asking = false
    val c = if (on) Consent.Granted else Consent.Denied
    if (consent != c) {
      prefs.edit().putString(CONSENT, c.name).putString(PENDING_RECORD, on.toString()).apply()
      consent = c
      flushRecord()
    }
    if (on) start() else stop()
  }

  /** Bekleyen rıza kaydını sunucuya yazar; oturum ya da bağlantı yoksa sonraki güncellemede yeniden dener. */
  private fun flushRecord() {
    if (!::prefs.isInitialized) return
    val granted = prefs.getString(PENDING_RECORD, null)?.toBooleanStrictOrNull() ?: return
    io.launch {
      try {
        Api.recordAdConsent(granted, TEXT_VERSION)
        if (prefs.getString(PENDING_RECORD, null) == granted.toString()) prefs.edit().remove(PENDING_RECORD).apply()
      } catch (e: Throwable) {
        android.util.Log.w("AdMeasurement", "ad consent record failed", e)
      }
    }
  }

  // ── Olaylar ──────────────────────────────────────────────────────────────

  fun registrationCompleted() {
    if (!::prefs.isInitialized) return
    if (started) sendRegistration() else prefs.edit().putBoolean(PENDING_REGISTRATION, true).apply()
  }

  fun photoPosted() {
    if (!::prefs.isInitialized || prefs.getBoolean(FIRST_PHOTO, false)) return
    prefs.edit().putBoolean(FIRST_PHOTO, true).apply()
    if (!started) return
    safely {
      if (metaReady) AppEventsLogger.newLogger(app).logEvent("first_photo")
      if (tiktokReady) TikTokBusinessSdk.trackTTEvent(TTBaseEvent.newBuilder("first_photo").build())
    }
  }

  fun purchased(price: Double?, currency: String?) {
    if (!started || price == null || price <= 0 || currency.isNullOrEmpty()) return
    safely {
      if (metaReady) AppEventsLogger.newLogger(app).logPurchase(BigDecimal.valueOf(price), Currency.getInstance(currency), Bundle())
      if (tiktokReady) {
        TikTokBusinessSdk.trackTTEvent(
          TTBaseEvent.newBuilder("Purchase").addProperty("value", price).addProperty("currency", currency).build(),
        )
      }
    }
  }

  // ── İç ───────────────────────────────────────────────────────────────────

  private fun start() {
    if (started || !enabled || !configured) return
    started = true
    safely {
      val id = metaAppId
      val token = metaClientToken
      if (id != null && token != null) {
        FacebookSdk.setApplicationId(id)
        FacebookSdk.setClientToken(token)
        FacebookSdk.setAutoLogAppEventsEnabled(false)
        FacebookSdk.setAdvertiserIDCollectionEnabled(true) // yalnız rıza verilmişken buraya gelinir
        AppEventsLogger.setFlushBehavior(AppEventsLogger.FlushBehavior.AUTO)
        @Suppress("DEPRECATION")
        FacebookSdk.sdkInitialize(app)
        AppEventsLogger.activateApp(app)
      }
    }
    safely {
      val ttId = tiktokAppId
      val token = tiktokToken
      if (ttId != null && token != null) {
        val config = TikTokBusinessSdk.TTConfig(app, token)
          .setAppId(app.packageName)
          .setTTAppId(ttId)
          .disableAutoEvents()
          .disableAutoEnhancedDataPostbackEvent()
        TikTokBusinessSdk.initializeSdk(config)
        TikTokBusinessSdk.startTrack()
      }
    }
    if (prefs.getBoolean(PENDING_REGISTRATION, false)) sendRegistration()
  }

  private fun stop() {
    if (!started) return
    started = false
    safely {
      if (metaReady) {
        FacebookSdk.setAdvertiserIDCollectionEnabled(false)
        AppEventsLogger.setFlushBehavior(AppEventsLogger.FlushBehavior.EXPLICIT_ONLY) // kuyruktaki olay gönderilmez
      }
    }
    safely { if (tiktokReady) TikTokBusinessSdk.destroy() }
  }

  private fun sendRegistration() {
    prefs.edit().putBoolean(PENDING_REGISTRATION, false).apply()
    safely {
      if (metaReady) AppEventsLogger.newLogger(app).logEvent(AppEventsConstants.EVENT_NAME_COMPLETED_REGISTRATION)
      if (tiktokReady) TikTokBusinessSdk.trackTTEvent(TTBaseEvent.newBuilder("Registration").build())
    }
  }

  /** Ölçüm uygulamayı asla düşürmemeli (yanlış kimlik, ağ yok vb.). */
  private inline fun safely(block: () -> Unit) {
    try { block() } catch (e: Throwable) { android.util.Log.w("AdMeasurement", "ad sdk", e) }
  }
}
