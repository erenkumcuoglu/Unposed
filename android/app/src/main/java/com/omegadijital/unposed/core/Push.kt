package com.omegadijital.unposed.core

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.omegadijital.unposed.BuildConfig
import com.omegadijital.unposed.MainActivity
import com.omegadijital.unposed.R
import com.omegadijital.unposed.UnposedApplication
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * Uzak bildirimler (FCM). Tasarım: ortak not bildirim-tasarim.md (Eren onayı 2026-12-03).
 * - Yalnız firebase-messaging; Firebase Analytics yok. Otomatik başlatma kapalı: belirteç yalnız giriş yapmış ve izin vermiş
 *   kullanıcıda üretilir, sunucuya register_push ile gider; çıkışta unregister_push ve belirteç silinir.
 * - Metinde kişi adı, mesaj içeriği ve fotoğraf yok (sunucu yazar). Üç olay üç kanal: messages, likes, matches.
 * - google-services.json yoksa (BuildConfig.PUSH_CONFIGURED false) hiçbir şey yapılmaz; Profil'de satır görünmez.
 */
object Push {
  /** Kanal kimliği = sunucunun data.kind değeri (message|like|match). */
  enum class Kind(val channel: String, val label: String) { MESSAGE("message", "Yeni mesaj"), LIKE("like", "Beğeni"), MATCH("match", "Eşleşme") }

  const val EXTRA_KIND = "push_kind"
  const val EXTRA_USER = "push_user"

  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
  private var lastToken: String? = null

  val configured: Boolean get() = BuildConfig.PUSH_CONFIGURED

  /** FCM'de sandbox yok; sunucu sözleşmesi Android için her zaman "production". */
  private const val ENV = "production"

  fun start(context: Context) {
    if (!configured) return
    if (Build.VERSION.SDK_INT >= 26) {
      val nm = context.getSystemService(NotificationManager::class.java)
      Kind.entries.forEach { k -> nm.createNotificationChannel(NotificationChannel(k.channel, k.label, NotificationManager.IMPORTANCE_DEFAULT)) }
    }
  }

  fun permitted(context: Context): Boolean =
    NotificationManagerCompat.from(context).areNotificationsEnabled() &&
      (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)

  /** İzin varsa belirteci alır ve sunucuya yazar. Giriş sonrası, izin verilince ve belirteç yenilenince çağrılır. */
  fun register(context: Context) {
    if (!configured || !permitted(context) || !Backend.configured) return
    scope.launch {
      runCatching {
        if (FirebaseApp.getApps(context).isEmpty()) FirebaseApp.initializeApp(context)
        val fm = FirebaseMessaging.getInstance()
        fm.isAutoInitEnabled = true
        val token = suspendCancellableCoroutine<String?> { c -> fm.token.addOnCompleteListener { t -> c.resume(if (t.isSuccessful) t.result else null) } }
          ?: return@launch
        sendToken(token)
      }.onFailure { log("kayıt: ${it.message}") }
    }
  }

  internal fun sendToken(token: String) {
    scope.launch {
      runCatching { Api.registerPush(token, ENV); lastToken = token; log("belirteç kaydedildi") }
        .onFailure { log("register_push: ${it.message}") }
    }
  }

  /** Çıkışta: sunucudaki kayıt ve cihazdaki belirteç silinir (oturum hâlâ açıkken çağrılmalı). */
  suspend fun unregister() {
    if (!configured) return
    runCatching {
      val fm = FirebaseMessaging.getInstance()
      val token = lastToken ?: suspendCancellableCoroutine<String?> { c -> fm.token.addOnCompleteListener { t -> c.resume(if (t.isSuccessful) t.result else null) } }
      if (token != null) Api.unregisterPush(token)
      fm.isAutoInitEnabled = false
      suspendCancellableCoroutine { c -> fm.deleteToken().addOnCompleteListener { c.resume(Unit) } }
      lastToken = null
    }.onFailure { log("çıkış: ${it.message}") }
  }

  /** Bildirime dokununca açılacak yer: mesaj ve eşleşme → sohbet (karşı kişi), beğeni → Erişim. */
  fun kindOf(raw: String?): Kind? = when (raw) {
    "message" -> Kind.MESSAGE
    "like" -> Kind.LIKE
    "match" -> Kind.MATCH
    else -> null
  }

  internal fun show(context: Context, msg: RemoteMessage) {
    val kind = kindOf(msg.data["kind"]) ?: Kind.MESSAGE
    // Sunucu yalnız gövde gönderir (başlık yok; sistem uygulama adını gösterir). data: kind, ref (karşı kişi; beğenide boş).
    val body = msg.notification?.body ?: msg.data["body"] ?: return
    val user = msg.data["ref"]?.takeIf { it.isNotBlank() }
    val intent = Intent(context, MainActivity::class.java)
      .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
      .putExtra(EXTRA_KIND, kind.name).putExtra(EXTRA_USER, user)
    val pi = PendingIntent.getActivity(context, kind.ordinal, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    val n = NotificationCompat.Builder(context, kind.channel)
      .setSmallIcon(R.drawable.ic_notification).setColor(ContextCompat.getColor(context, R.color.accent))
      .setContentText(body).setAutoCancel(true).setContentIntent(pi)
      // Kilit ekranında da aynı metin (kişi adı yok); yine de ayrıntı gizli tutulur.
      .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
      .build()
    if (permitted(context)) runCatching { NotificationManagerCompat.from(context).notify(msg.notification?.tag ?: kind.channel, 0, n) }
  }

  private fun log(m: String) { if (BuildConfig.DEBUG) Log.d("UnposedPush", m) }
}

/** FCM: yeni belirteç ve uygulama açıkken gelen bildirimler (arka planda "notification" yükünü sistem gösterir). */
class PushService : FirebaseMessagingService() {
  override fun onNewToken(token: String) {
    if (Push.permitted(this)) Push.sendToken(token)
  }

  override fun onMessageReceived(message: RemoteMessage) {
    Push.show(this, message)
    // Açık ekranlar (sohbet listesi, rozetler) tazelensin.
    (application as? UnposedApplication)?.model?.let { m -> m.scope.launch { m.refreshQuietly(); m.chatRevision += 1 } }
  }
}
