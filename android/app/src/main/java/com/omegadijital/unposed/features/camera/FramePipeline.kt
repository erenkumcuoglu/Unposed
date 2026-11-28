package com.omegadijital.unposed.features.camera

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.round
import kotlin.math.sqrt

/**
 * Çekimden sonra cihazda: 3:4 kırpma, iki boy (1080×1440 ve 360×480 JPEG, kalite 70), meta veri temizliği
 * (Bitmap.compress EXIF ve konum bilgisi yazmaz) ve boş/karanlık kare kontrolü. Müstehcenlik modeli ayrı iş: #10.
 * iOS FramePipeline ile aynı eşikler.
 */
object FramePipeline {
  class Output(val full: ByteArray, val thumb: ByteArray, val preview: Bitmap, val thumbBitmap: Bitmap, val check: Map<String, Double>)
  class Rejection : Exception()

  fun process(image: Bitmap): Output {
    val fullImg = render(image, 1080, 1440)
    val thumbImg = render(image, 360, 480)
    val (mean, deviation) = luminance(thumbImg)
    // Eşikler ilk tahmindir; gerçek karelerle ayarlanmalı (tahlil §2.5).
    if (mean < 0.06) throw Rejection()
    if (deviation < 0.025) throw Rejection()
    return Output(
      jpeg(fullImg), jpeg(thumbImg), fullImg, thumbImg,
      mapOf("mean_luma" to round(mean * 1000) / 1000, "luma_sd" to round(deviation * 1000) / 1000),
    )
  }

  private fun jpeg(b: Bitmap): ByteArray = ByteArrayOutputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 70, it); it.toByteArray() }

  /** Ortayı 3:4 kırparak hedef boya çizer. */
  private fun render(image: Bitmap, w: Int, h: Int): Bitmap {
    val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val scale = max(w.toFloat() / image.width, h.toFloat() / image.height)
    val sw = image.width * scale; val sh = image.height * scale
    val dst = RectF((w - sw) / 2, (h - sh) / 2, (w + sw) / 2, (h + sh) / 2)
    Canvas(out).apply {
      drawColor(Color.BLACK)
      drawBitmap(image, Rect(0, 0, image.width, image.height), dst, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
    }
    return out
  }

  private fun luminance(image: Bitmap): Pair<Double, Double> {
    val n = 32
    val small = Bitmap.createScaledBitmap(image, n, n, true)
    val px = IntArray(n * n)
    small.getPixels(px, 0, n, 0, 0, n, n)
    val values = px.map { c -> (0.2126 * Color.red(c) + 0.7152 * Color.green(c) + 0.0722 * Color.blue(c)) / 255 }
    val mean = values.average()
    val variance = values.sumOf { (it - mean) * (it - mean) } / values.size
    return mean to sqrt(variance)
  }
}

/**
 * Emülatörde kamera yoksa açıkça işaretli bir örnek kare üretir. Yalnızca hata ayıklama derlemesinde ve
 * kamera bulunamadığında kullanılır (iOS'taki simülatör örnek karesinin karşılığı).
 */
object SampleFrame {
  fun make(seed: Int): Bitmap {
    val w = 1080; val h = 1440
    val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val c = Canvas(b)
    val hue = (seed % 12) / 12f * 360f
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    p.shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(),
      Color.HSVToColor(floatArrayOf(hue, 0.5f, 0.7f)), Color.HSVToColor(floatArrayOf((hue + 29) % 360, 0.7f, 0.2f)), Shader.TileMode.CLAMP)
    c.drawRect(0f, 0f, w.toFloat(), h.toFloat(), p)
    p.shader = null
    p.color = Color.argb(31, 255, 255, 255)
    for (k in 0 until 6) {
      val r = (140 + (seed * 53 + k * 97) % 240).toFloat()
      c.drawCircle(((seed * 131 + k * 211) % 1080).toFloat(), ((seed * 71 + k * 173) % 1440).toFloat(), r, p)
    }
    var y = h * 0.40f
    val big = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; textSize = 64f; typeface = Typeface.DEFAULT_BOLD; textAlign = Paint.Align.CENTER }
    val small = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(204, 255, 255, 255); textSize = 32f; textAlign = Paint.Align.CENTER }
    for ((line, paint) in listOf("EMÜLATÖR" to big, "ÖRNEK KARESİ" to big, "Gerçek kamera değil" to small, "yalnızca geliştirme" to small)) {
      y += paint.textSize + 6
      c.drawText(line, w / 2f, y, paint)
    }
    return b
  }
}
