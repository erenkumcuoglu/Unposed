package com.omegadijital.unposed.features.onboarding

import android.provider.Settings
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.design.Palette

/**
 * Konum ekranının arka planı: koyu, sade bir şehir haritası çizimi (gerçek harita değil). iOS MapIllustration ile aynı.
 * Ortada yaklaşık konumu anlatan geniş bir halka ve atan bir iğne: "tam konum değil, şehrin".
 */
@Composable
fun MapIllustration(modifier: Modifier = Modifier) {
  val context = LocalContext.current
  val reduce = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
  val phase by rememberInfiniteTransition(label = "pulse").animateFloat(
    0f, 1f, infiniteRepeatable(tween(2400, easing = LinearEasing), RepeatMode.Restart), label = "p",
  )
  Box(modifier.fillMaxSize().background(Color(0xFF15110F)).clearAndSetSemantics { }) {
    Canvas(Modifier.fillMaxSize()) {
      drawMap()
      val pin = Offset(size.width * 0.52f, size.height * 0.34f)
      val r = 110.dp.toPx()
      drawCircle(Palette.accent.copy(alpha = 0.10f), r, pin)
      drawCircle(
        Palette.accent.copy(alpha = 0.35f), r - 0.75.dp.toPx(), pin,
        style = Stroke(1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 6.dp.toPx()))),
      )
      val p = if (reduce) 0.4f else phase
      drawCircle(Palette.accent.copy(alpha = 0.5f * (1 - p)), (20 + 70 * p).dp.toPx(), pin, style = Stroke(2.dp.toPx()))
      // İğne
      val head = Offset(pin.x, pin.y - 22.dp.toPx())
      val pr = 20.dp.toPx()
      drawCircle(Color.Black.copy(alpha = 0.35f), pr, head + Offset(0f, 4.dp.toPx()))
      drawCircle(Palette.accent, pr, head)
      drawCircle(Palette.accentInk, 6.dp.toPx(), head)
      // Alttaki pencereye doğru kararır.
      drawRect(Brush.verticalGradient(0.45f to Color.Transparent, 0.8f to Palette.ink.copy(alpha = 0.95f)))
    }
  }
}

private fun DrawScope.drawMap() {
  val w = size.width; val h = size.height
  // Su: kıvrımlı bir boğaz şeridi
  val water = Path().apply {
    moveTo(w * 0.70f, -10f)
    cubicTo(w * 0.62f, h * 0.15f, w * 0.90f, h * 0.30f, w * 0.78f, h * 0.45f)
    cubicTo(w * 0.66f, h * 0.60f, w * 0.70f, h * 0.85f, w * 0.62f, h + 10)
    lineTo(w * 0.92f, h + 10)
    cubicTo(w * 0.95f, h * 0.80f, w * 0.86f, h * 0.60f, w * 0.98f, h * 0.45f)
    cubicTo(w * 1.08f, h * 0.30f, w * 0.80f, h * 0.12f, w * 0.86f, -10f)
    close()
  }
  drawPath(water, Color(0xFF1B2630))
  // Parklar
  val d = density
  for ((x, y, r) in listOf(Triple(0.18f, 0.22f, 46f), Triple(0.38f, 0.62f, 34f), Triple(0.55f, 0.10f, 26f))) {
    val rr = r * d
    drawOval(Color(0xFF1C2219), Offset(w * x - rr, h * y - rr * 0.7f), Size(rr * 2, rr * 1.4f))
  }
  // Ara sokaklar: hafif eğik bir ızgara (sabit tohum, her açılışta aynı)
  var state = 7L
  fun rnd(lo: Float, hi: Float): Float {
    state = state * 6364136223846793005L + 1442695040888963407L
    return lo + (hi - lo) * ((state ushr 11).toDouble() / (1L shl 53).toDouble()).toFloat()
  }
  val minor = Path()
  for (i in 0 until 14) {
    val y = h * i / 13f + rnd(-10f, 10f) * d
    minor.moveTo(-20f, y); minor.lineTo(w + 20, y + rnd(-30f, 30f) * d)
  }
  for (i in 0 until 9) {
    val x = w * i / 8f + rnd(-12f, 12f) * d
    minor.moveTo(x, -20f); minor.lineTo(x + rnd(-40f, 40f) * d, h + 20)
  }
  drawPath(minor, Palette.paper.copy(alpha = 0.06f), style = Stroke(1.dp.toPx()))
  // Ana yollar
  val major = Path().apply {
    moveTo(-20f, h * 0.40f); cubicTo(w * 0.25f, h * 0.30f, w * 0.45f, h * 0.42f, w * 0.72f, h * 0.30f)
    moveTo(w * 0.30f, -20f); cubicTo(w * 0.40f, h * 0.35f, w * 0.20f, h * 0.70f, w * 0.45f, h + 20)
    moveTo(w * 0.66f, h * 0.52f); lineTo(w * 0.98f, h * 0.48f) // köprü
  }
  drawPath(major, Palette.paper.copy(alpha = 0.14f), style = Stroke(3.dp.toPx()))
}
