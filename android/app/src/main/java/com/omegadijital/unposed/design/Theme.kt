package com.omegadijital.unposed.design

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.omegadijital.unposed.R

/** Prototipteki (prototype/index.html, alpha 0.2) renk belirteçleri; iOS Palette ile birebir. */
object Palette {
  val ink = Color(0xFF0E0C0B)        // ana zemin
  val surface = Color(0xFF1A1614)    // alan, kart
  val raised = Color(0xFF26201D)     // yükseltilmiş, ikincil buton
  val paper = Color(0xFFF4EFE8)      // metin, birincil buton
  val muted = Color(0xFFA89E93)      // ikincil metin
  val line = Color(0x1FF4EFE8)       // paper %12
  val accent = Color(0xFFFF5A36)     // turuncu vurgu
  val accentInk = Color(0xFF1B0802)  // vurgu üstündeki metin
  val accentDeep = Color(0xFFB5300F) // paper dolgusu üstündeki eylem metni
  val ok = Color(0xFF9AD68B)
  val danger = Color(0xFFFFB4A3)
  val placeholder = Color(0xFF8D8379)
}

/** Başlıklar Bricolage Grotesque (değişken yazı tipi: opsz 96, wght 800/600), gövde sistem yazı tipi. */
@OptIn(ExperimentalTextApi::class)
object Typo {
  private val families = HashMap<Pair<Int, Int>, FontFamily>()

  private fun bricolage(size: Float, weight: Int): FontFamily {
    val opsz = size.coerceIn(12f, 96f).toInt()
    return families.getOrPut(weight to opsz) {
      FontFamily(
        Font(
          R.font.bricolage, FontWeight(weight),
          variationSettings = FontVariation.Settings(FontVariation.weight(weight), FontVariation.Setting("opsz", opsz.toFloat())),
        )
      )
    }
  }

  /** Başlık: sıkı harf aralığı (prototip: letter-spacing -.03em). */
  fun display(size: Float, weight: Int = 800, tracking: Float = -0.03f) = TextStyle(
    fontFamily = bricolage(size, weight), fontWeight = FontWeight(weight), fontSize = size.sp,
    letterSpacing = tracking.em, lineHeight = (size * 1.05f).sp,
  )

  fun body(size: Float = 15f, weight: FontWeight = FontWeight.Normal) =
    TextStyle(fontSize = size.sp, fontWeight = weight, lineHeight = (size * 1.35f).sp)
}

object Motion {
  /** cubic-bezier(.16,1,.3,1) */
  val easing = CubicBezierEasing(0.16f, 1f, 0.3f, 1f)
  fun <T> ease(ms: Int = 500) = tween<T>(ms, easing = easing)
}
