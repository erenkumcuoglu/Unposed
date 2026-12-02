package com.omegadijital.unposed.core

import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.util.Log
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import com.omegadijital.unposed.BuildConfig
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.UUID
import kotlin.random.Random
import com.omegadijital.unposed.app.Phase as P

/**
 * Stüdyo kullanım analitiği (CMS · omega-analytics). Sözleşme: `cms/docs/ingest-sozlesmesi.md`.
 * iOS'taki `OmegaAnalytics` Swift paketinin Kotlin karşılığı; davranış ve sınırlar onunla aynı tutulur.
 *
 * - Kurulum başına rastgele kimlik (anon_id). Reklam kimliği, cihaz modeli, IP yok.
 * - Kalıcı kuyruk (`files/omega-analytics/queue.jsonl`), en çok 1.000 olay ve 7 gün.
 * - 20 olayda ya da 30 saniyede bir, arka plana geçişte gönderim; paket başına en çok 100 olay.
 * - 2xx: paket silinir. 400/413/422: paket atılır, `client_dropped` ile bildirilir.
 *   Ağ hatası, 5xx, 401/403/404/408/429: olaylar kalır, üstel bekleme (≤ 5 dk, %20 sapma) ile yeniden denenir.
 * - Adres ya da anahtar boşsa istemci kapalıdır; hiçbir şey kaydedilmez.
 */
object Analytics {
  private const val TAG = "OmegaAnalytics"
  const val APP = "unposed"
  private const val MAX_QUEUE = 1000
  private const val MAX_AGE_MS = 7L * 24 * 3600 * 1000
  private const val SESSION_TIMEOUT_MS = 30L * 60 * 1000
  private const val FLUSH_THRESHOLD = 20
  private const val FLUSH_INTERVAL_MS = 30_000L
  private const val MAX_BACKOFF_S = 300.0
  const val MAX_BATCH = 100
  const val MAX_PROPS_BYTES = 2048
  const val MAX_STRING = 200

  @OptIn(ExperimentalSerializationApi::class)
  internal val json = Json { ignoreUnknownKeys = true; explicitNulls = true; encodeDefaults = true }

  @Serializable
  internal data class State(
    @SerialName("anon_id") val anonId: String,
    @SerialName("user_id") var userId: String? = null,
    var enabled: Boolean = true,
    @SerialName("client_dropped") var clientDropped: Int = 0,
  )

  @Serializable
  internal data class Event(
    val id: String,
    val ts: String,
    val name: String,
    @SerialName("anon_id") val anonId: String,
    @OptIn(ExperimentalSerializationApi::class) @EncodeDefault @SerialName("user_id") val userId: String? = null,
    @SerialName("session_id") val sessionId: String,
    val seq: Int,
    @SerialName("app_version") val appVersion: String,
    val build: String,
    @SerialName("os_version") val osVersion: String,
    @SerialName("device_class") val deviceClass: String,
    val locale: String,
    @OptIn(ExperimentalSerializationApi::class) @EncodeDefault var storefront: String? = null,
    val env: String,
    val props: JsonObject,
  )

  @Serializable
  internal data class Body(
    val app: String,
    @SerialName("client_dropped") val clientDropped: Int,
    val events: List<Event>,
  )

  @OptIn(ExperimentalCoroutinesApi::class)
  private val serial = Dispatchers.IO.limitedParallelism(1)
  private val scope = CoroutineScope(SupervisorJob() + serial)

  private var endpoint = ""
  private var key = ""
  private var configured = false
  private lateinit var dir: File
  private lateinit var state: State
  private val queue = ArrayList<Event>()
  private var sessionId: String? = null
  private var seq = 0
  private var backgroundedAt: Long? = null
  private var hasActivated = false
  private var storefront: String? = null
  private var flushing = false
  private var failures = 0
  private var nextRetryAt = 0L
  private var timer: Job? = null
  private lateinit var device: Device

  private data class Device(val appVersion: String, val build: String, val osVersion: String, val deviceClass: String, val locale: String)

  private val env get() = if (BuildConfig.DEBUG) "dev" else "prod"

  /** Application.onCreate içinde bir kez. Yaşam döngüsünü kendisi izler. */
  fun start(context: Context) {
    val url = BuildConfig.ANALYTICS_URL.trimEnd('/')
    val k = BuildConfig.ANALYTICS_KEY
    if (url.isEmpty() || k.isEmpty()) { log("adres ya da anahtar yok; analitik kapalı"); return }
    endpoint = url; key = k
    val app = context.applicationContext
    device = Device(
      appVersion = BuildConfig.VERSION_NAME,
      build = BuildConfig.VERSION_CODE.toString(),
      osVersion = Build.VERSION.RELEASE ?: "unknown",
      deviceClass = if ((app.resources.configuration.screenLayout and Configuration.SCREENLAYOUT_SIZE_MASK) >= Configuration.SCREENLAYOUT_SIZE_LARGE) "AndroidTablet" else "Android",
      locale = Locale.getDefault().let { if (it.country.isEmpty()) it.language else "${it.language}_${it.country}" },
    )
    dir = File(app.filesDir, "omega-analytics").apply { mkdirs() }
    configured = true
    scope.launch {
      val loaded = runCatching { json.decodeFromString<State>(File(dir, "state.json").readText()) }.getOrNull()
      val fresh = loaded == null
      state = loaded ?: State(anonId = newId()).also { saveState(it) }
      queue.addAll(loadQueue())
      val hadLeftovers = queue.isNotEmpty()
      if (fresh) trackNow("app_first_opened", emptyMap())
      prune()
      if (hadLeftovers) requestFlush(force = false)
    }
    ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
      override fun onStart(owner: LifecycleOwner) { scope.launch { didBecomeActive() } }
      override fun onStop(owner: LifecycleOwner) { scope.launch { didEnterBackground() } }
    })
  }

  /** Play vitrin ülkesi (ISO 3166 alfa-3, iOS'taki "TUR" biçimi). Mağaza bağlanınca bir kez verilir. */
  fun setStorefront(alpha2: String?) {
    if (!configured) return
    val code = alpha2?.takeIf { it.isNotBlank() }?.let { runCatching { Locale("", it).isO3Country }.getOrNull() ?: it }?.uppercase()
    scope.launch { storefront = code }
  }

  fun track(name: String, props: Map<String, Any?> = emptyMap()) {
    if (!configured) return
    scope.launch { trackNow(name, props) }
  }

  /** Giriş yapan hesabın kimliği. Aynı kimlik tekrar verilirse yeni olay yazılmaz. */
  fun identify(userId: String) {
    if (!configured) return
    scope.launch {
      if (state.userId == userId) return@launch
      state.userId = userId; saveState(state)
      trackNow("user_identified", emptyMap())
    }
  }

  /** Çıkışta: user_id temizlenir, kurulum kimliği korunur. */
  fun reset() {
    if (!configured) return
    scope.launch { state.userId = null; saveState(state) }
  }

  // Olay toplama

  internal fun propsObject(props: Map<String, Any?>): JsonObject? {
    val map = LinkedHashMap<String, JsonElement>()
    for ((k, v) in props) {
      map[k] = when (v) {
        null -> continue
        is String -> if (v.length > MAX_STRING) return null else JsonPrimitive(v)
        is Boolean -> JsonPrimitive(v)
        is Int -> JsonPrimitive(v)
        is Long -> JsonPrimitive(v)
        is Double -> if (v.isNaN() || v.isInfinite()) return null else JsonPrimitive(v)
        is Float -> if (v.isNaN() || v.isInfinite()) return null else JsonPrimitive(v.toDouble())
        is Number -> JsonPrimitive(v.toDouble())
        else -> return null
      }
    }
    val obj = JsonObject(map)
    return if (obj.toString().toByteArray().size > MAX_PROPS_BYTES) null else obj
  }

  private fun trackNow(name: String, props: Map<String, Any?>) {
    if (!state.enabled) return
    val obj = propsObject(props) ?: run { log("'$name' atıldı: props sınırı aşıldı"); addDropped(1); return }
    if (sessionId == null) startSession()
    val e = Event(
      id = newId(), ts = timestamp(System.currentTimeMillis()), name = name,
      anonId = state.anonId, userId = state.userId, sessionId = sessionId!!, seq = seq,
      appVersion = device.appVersion, build = device.build, osVersion = device.osVersion,
      deviceClass = device.deviceClass, locale = device.locale, storefront = storefront, env = env, props = obj,
    )
    seq += 1
    queue.add(e)
    appendLine(e)
    if (queue.size > MAX_QUEUE) prune()
    if (queue.size >= FLUSH_THRESHOLD) requestFlush(force = false)
  }

  // Yaşam döngüsü ve oturum

  private fun didBecomeActive() {
    val now = System.currentTimeMillis()
    val long = backgroundedAt?.let { now - it > SESSION_TIMEOUT_MS } ?: false
    if (sessionId == null || long) startSession()
    backgroundedAt = null
    trackNow("app_opened", mapOf("source" to if (hasActivated) "foreground" else "launch"))
    hasActivated = true
    if (timer == null) timer = scope.launch {
      while (isActive) { delay(FLUSH_INTERVAL_MS); requestFlush(force = false) }
    }
  }

  private fun didEnterBackground() {
    backgroundedAt = System.currentTimeMillis()
    timer?.cancel(); timer = null
    requestFlush(force = false)
  }

  private fun startSession() { sessionId = newId(); seq = 0 }

  // Kuyruk sınırları

  private fun prune() {
    val before = queue.size
    val cutoff = System.currentTimeMillis() - MAX_AGE_MS
    queue.removeAll { e -> runCatching { Instant.parse(e.ts).toEpochMilli() }.getOrNull()?.let { it < cutoff } ?: true }
    if (queue.size > MAX_QUEUE) repeat(queue.size - MAX_QUEUE) { queue.removeAt(0) }
    val removed = before - queue.size
    if (removed > 0) { log("$removed olay sınır nedeniyle atıldı"); rewriteQueue(); addDropped(removed) }
  }

  private fun addDropped(n: Int) { state.clientDropped += n; saveState(state) }

  // Gönderim

  private fun requestFlush(force: Boolean) {
    if (flushing || !state.enabled || queue.isEmpty()) return
    if (!force && System.currentTimeMillis() < nextRetryAt) return
    flushing = true
    scope.launch { try { performFlush() } finally { flushing = false } }
  }

  private suspend fun performFlush() {
    prune()
    while (state.enabled && queue.isNotEmpty()) {
      val batch = queue.take(MAX_BATCH).map { if (it.storefront == null) it.copy(storefront = storefront) else it }
      val ids = batch.mapTo(HashSet()) { it.id }
      val reported = state.clientDropped
      val body = json.encodeToString(Body.serializer(), Body(APP, reported, batch))
      val status = withContext(Dispatchers.IO) { send(body) }
      when {
        status == null -> { registerFailure(); return }
        status in 200..299 -> {
          removeIds(ids)
          state.clientDropped = maxOf(0, state.clientDropped - reported); saveState(state)
          failures = 0; nextRetryAt = 0
        }
        status == 400 || status == 413 || status == 422 -> {
          log("HTTP $status: ${batch.size} olay atıldı")
          removeIds(ids); addDropped(batch.size)
        }
        else -> { log("HTTP $status"); registerFailure(); return }
      }
    }
  }

  private fun registerFailure() {
    failures += 1
    val base = minOf(MAX_BACKOFF_S, Math.pow(2.0, failures.toDouble()))
    val wait = base * (1 + Random.nextDouble(0.0, 0.2))
    nextRetryAt = System.currentTimeMillis() + (wait * 1000).toLong()
  }

  /** HTTP durum kodu; ağ hatasında null. Çerez ve önbellek kullanılmaz. */
  private fun send(body: String): Int? = try {
    val c = URL("$endpoint/rest/v1/rpc/ingest").openConnection() as HttpURLConnection
    c.requestMethod = "POST"; c.connectTimeout = 30_000; c.readTimeout = 30_000
    c.useCaches = false; c.doOutput = true
    c.setRequestProperty("apikey", key)
    c.setRequestProperty("Authorization", "Bearer $key")
    c.setRequestProperty("Content-Type", "application/json")
    c.outputStream.use { it.write(body.toByteArray()) }
    val code = c.responseCode
    runCatching { (if (code < 400) c.inputStream else c.errorStream)?.use { s -> log("HTTP $code ${s.readBytes().decodeToString().take(200)}") } }
    c.disconnect()
    code
  } catch (e: Exception) { log("ağ hatası: ${e.message}"); null }

  // Depolama

  private fun saveState(s: State) {
    runCatching { atomicWrite(File(dir, "state.json"), json.encodeToString(State.serializer(), s)) }
  }

  private fun loadQueue(): List<Event> =
    runCatching { File(dir, "queue.jsonl").readLines() }.getOrDefault(emptyList())
      .mapNotNull { l -> if (l.isBlank()) null else runCatching { json.decodeFromString(Event.serializer(), l) }.getOrNull() }

  private fun appendLine(e: Event) {
    runCatching { File(dir, "queue.jsonl").appendText(json.encodeToString(Event.serializer(), e) + "\n") }
  }

  private fun rewriteQueue() {
    runCatching { atomicWrite(File(dir, "queue.jsonl"), queue.joinToString("") { json.encodeToString(Event.serializer(), it) + "\n" }) }
  }

  private fun removeIds(ids: Set<String>) { queue.removeAll { it.id in ids }; rewriteQueue() }

  private fun atomicWrite(f: File, text: String) {
    val tmp = File(f.parentFile, f.name + ".tmp")
    tmp.writeText(text)
    if (!tmp.renameTo(f)) { f.delete(); tmp.renameTo(f) }
  }

  internal fun newId() = UUID.randomUUID().toString().lowercase()
  internal fun timestamp(ms: Long): String = Instant.ofEpochMilli(ms).truncatedTo(ChronoUnit.MILLIS).let {
    // Her zaman milisaniyeli: 2026-11-27T18:04:05.123Z
    java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(java.time.ZoneOffset.UTC).format(it)
  }

  private fun log(m: String) { if (BuildConfig.DEBUG) Log.d(TAG, m) }
}

/**
 * Kayıt akışı adımları ekran geçişlerinden çıkarılır; yalnız ilk kayıtta yazılır (dönen kullanıcı girişte adım üretmez).
 * Adımlar: 1 intro (tanıtım geçildi), 2 sign_in, 3 profile, 4 app_lock, 5 city. Sonda onboarding_completed {duration_sec}.
 * Başlangıç zamanı cihazda saklanır; uygulama arada kapansa da süre doğru hesaplanır.
 */
class OnboardingAnalytics(context: Context) {
  private val prefs = context.getSharedPreferences("omega-analytics", Context.MODE_PRIVATE)

  fun transition(old: P, new: P) {
    when {
      old == P.Splash && new == P.SignIn -> { begin(); step(1, "intro") }
      old == P.SignIn && new == P.Setup -> { begin(); step(2, "sign_in") }
      old == P.Setup && new != P.Setup && new != P.SignIn && new != P.Splash -> step(3, "profile")
      old == P.AppLockOffer && new != P.SignIn && new != P.Splash -> step(4, "app_lock")
      (old == P.Location || old == P.PickCity) && new == P.Main -> {
        step(5, "city")
        val start = prefs.getLong("onboarding_start", 0L)
        val sec = if (start > 0) ((System.currentTimeMillis() - start) / 1000).coerceAtLeast(0) else 0
        Analytics.track("onboarding_completed", mapOf("duration_sec" to sec))
        prefs.edit().remove("onboarding_start").apply()
      }
    }
  }

  private fun begin() { if (!prefs.contains("onboarding_start")) prefs.edit().putLong("onboarding_start", System.currentTimeMillis()).apply() }
  private fun step(n: Int, name: String) = Analytics.track("onboarding_step_completed", mapOf("step" to n, "step_name" to name))
}
