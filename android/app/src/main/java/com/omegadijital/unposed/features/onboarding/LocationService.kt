package com.omegadijital.unposed.features.onboarding

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Looper
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.Locale
import kotlin.coroutines.resume
import kotlin.math.roundToLong

/**
 * Yaklaşık konumdan il adı. Ham koordinat saklanmaz; sunucuya yalnızca iki ondalığa yuvarlanmış değer gider,
 * sunucu da yalnızca il kimliğini saklar. Yalnızca ACCESS_COARSE_LOCATION.
 */
class LocationService(private val context: Context) {
  data class Fix(val latitude: Double, val longitude: Double, val area: String?)
  class Denied : Exception()
  class Unavailable : Exception()

  private val prefs = context.getSharedPreferences("unposed", Context.MODE_PRIVATE)
  private val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager

  val isAuthorized: Boolean
    get() = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

  /** İzin en az bir kez soruldu ve verilmedi. */
  val isDenied: Boolean get() = asked && !isAuthorized

  var asked: Boolean
    get() = prefs.getBoolean("location.asked", false)
    set(v) { prefs.edit().putBoolean("location.asked", v).apply() }

  @SuppressLint("MissingPermission")
  suspend fun currentCity(): Fix {
    if (!isAuthorized) throw Denied()
    val loc = withTimeoutOrNull(15_000) { fresh() } ?: last() ?: throw Unavailable()
    // Koordinat cihazda iki ondalığa (~1 km) yuvarlanır; il adı çözümlemesine (Google) ve sunucuya yalnız bu gider.
    // İl adı olmadan sunucunun "en yakın il merkezi" seçimi sınırda yanılıyor (ör. Tuzla, Gebze → Yalova), bu yüzden
    // çözümleme şimdilik kalıyor. Kalıcı çözüm: sunucuda il sınırlarıyla eşleme (iOS/sunucu oturumuyla konuşuldu).
    val lat = (loc.latitude * 100).roundToLong() / 100.0
    val lon = (loc.longitude * 100).roundToLong() / 100.0
    val area = withContext(Dispatchers.IO) { adminArea(lat, lon) }
    return Fix(lat, lon, area)
  }

  private fun providers(): List<String> {
    val enabled = manager.getProviders(true)
    val order = buildList {
      if (Build.VERSION.SDK_INT >= 31) add(LocationManager.FUSED_PROVIDER)
      add(LocationManager.NETWORK_PROVIDER)
      add(LocationManager.GPS_PROVIDER)
      add(LocationManager.PASSIVE_PROVIDER)
    }
    return order.filter { it in enabled }
  }

  @SuppressLint("MissingPermission")
  private fun last(): Location? =
    providers().mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }.maxByOrNull { it.time }

  /** Etkin sağlayıcıların hepsine aynı anda sorar, ilk gelen konumu alır (emülatör ve GMS'siz cihazlar dahil). */
  private suspend fun fresh(): Location? = coroutineScope {
    val list = providers().filter { it != LocationManager.PASSIVE_PROVIDER }
    if (list.isEmpty()) return@coroutineScope null
    val ch = Channel<Location?>(list.size)
    val jobs = list.map { p -> launch { ch.send(fresh(p)) } }
    var result: Location? = null
    for (k in list.indices) { result = ch.receive(); if (result != null) break }
    jobs.forEach { it.cancel() }
    result
  }

  @SuppressLint("MissingPermission")
  private suspend fun fresh(provider: String): Location? {
    return suspendCancellableCoroutine { cont ->
      if (Build.VERSION.SDK_INT >= 30) {
        val signal = android.os.CancellationSignal()
        cont.invokeOnCancellation { signal.cancel() }
        runCatching {
          manager.getCurrentLocation(provider, signal, ContextCompat.getMainExecutor(context)) { l -> if (cont.isActive) cont.resume(l) }
        }.onFailure { if (cont.isActive) cont.resume(null) }
      } else {
        val listener = object : LocationListener {
          override fun onLocationChanged(l: Location) { if (cont.isActive) cont.resume(l) }
          @Deprecated("") override fun onStatusChanged(p: String?, s: Int, e: android.os.Bundle?) {}
          override fun onProviderEnabled(p: String) {}
          override fun onProviderDisabled(p: String) {}
        }
        cont.invokeOnCancellation { manager.removeUpdates(listener) }
        @Suppress("DEPRECATION")
        runCatching { manager.requestSingleUpdate(provider, listener, Looper.getMainLooper()) }
          .onFailure { if (cont.isActive) cont.resume(null) }
      }
    }
  }

  private fun adminArea(lat: Double, lon: Double): String? = runCatching {
    if (!Geocoder.isPresent()) return null
    @Suppress("DEPRECATION")
    Geocoder(context, Locale("tr", "TR")).getFromLocation(lat, lon, 1)?.firstOrNull()?.adminArea
  }.getOrNull()
}
