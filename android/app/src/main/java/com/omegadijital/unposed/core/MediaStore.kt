package com.omegadijital.unposed.core

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import io.github.jan.supabase.storage.storage
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL
import kotlin.time.Duration.Companion.seconds

/**
 * Kareler gizli depoda; herkese açık adres yok. Süreli imzalı adresler toplu alınır ve süresi boyunca yeniden
 * kullanılır. Görseller yola göre bellekte tutulur. Diske yazılmaz.
 */
object MediaStore {
  private const val TTL = 600 // saniye
  private val urls = HashMap<String, Pair<String, Long>>()
  private val images = object : LruCache<String, Bitmap>(48 * 1024 * 1024) {
    override fun sizeOf(key: String, value: Bitmap) = value.byteCount
  }
  private val inflight = HashMap<String, CompletableDeferred<Bitmap?>>()

  /** Oturumdaki kullanıcının klasörü ("{uid}/"): kendi kareleri ekran kaydında bulanıklaşmaz. */
  @Volatile var ownerPrefix: String? = null
  fun isOwn(path: String) = ownerPrefix?.let { path.startsWith(it) } ?: false

  fun cached(path: String): Bitmap? = images.get(path)

  /** Akış açılırken küçük görsellerin adreslerini tek istekte alır. */
  suspend fun prefetchUrls(paths: List<String>) {
    val now = System.currentTimeMillis()
    val missing = synchronized(urls) { paths.distinct().filter { (urls[it]?.second ?: 0) <= now } }
    if (missing.isEmpty()) return
    val results = runCatching { Backend.client.storage.from("photos").createSignedUrls(TTL.seconds, missing) }.getOrNull() ?: return
    val until = now + (TTL - 60) * 1000L
    synchronized(urls) {
      for (r in results) {
        val signed = r.signedURL
        if (signed.isNullOrEmpty()) continue
        urls[r.path] = absolute(signed) to until
      }
    }
  }

  private fun absolute(signed: String): String = when {
    signed.startsWith("http") -> signed
    signed.startsWith("/storage/") -> Backend.url + signed
    else -> Backend.url + "/storage/v1" + (if (signed.startsWith("/")) signed else "/$signed")
  }

  suspend fun image(path: String): Bitmap? {
    cached(path)?.let { return it }
    val existing: CompletableDeferred<Bitmap?>?
    val mine = CompletableDeferred<Bitmap?>()
    synchronized(inflight) {
      existing = inflight[path]
      if (existing == null) inflight[path] = mine
    }
    if (existing != null) return existing.await()
    val img = runCatching { load(path) }.getOrNull()
    if (img != null) images.put(path, img)
    synchronized(inflight) { inflight.remove(path) }
    mine.complete(img)
    return img
  }

  private suspend fun load(path: String): Bitmap? {
    prefetchUrls(listOf(path))
    val url = synchronized(urls) { urls[path]?.first } ?: return null
    return withContext(Dispatchers.IO) {
      val conn = URL(url).openConnection() as HttpURLConnection
      try {
        conn.connectTimeout = 15_000; conn.readTimeout = 20_000
        if (conn.responseCode != 200) return@withContext null
        conn.inputStream.use { BitmapFactory.decodeStream(it) }
      } finally { conn.disconnect() }
    }
  }

  /** Az önce çekilen kareyi yeniden indirmemek için. */
  fun store(image: Bitmap, path: String) { images.put(path, image) }
}
