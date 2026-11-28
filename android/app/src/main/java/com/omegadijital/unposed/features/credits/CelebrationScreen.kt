package com.omegadijital.unposed.features.credits

import android.provider.Settings
import android.view.HapticFeedbackConstants
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.monospacedDigits
import kotlin.random.Random

/** Satın alma sonrası kutlama (prototip #party): konfeti ve yeni bakiye. */
@Composable
fun CelebrationScreen(credits: Int) {
  val app = LocalApp.current
  val view = LocalView.current
  BackHandler { app.celebration = null }
  LaunchedEffect(credits) { view.performHapticFeedback(HapticFeedbackConstants.CONFIRM) }
  Box(Modifier.fillMaxSize().background(Palette.ink)) {
    Confetti()
    Column(Modifier.fillMaxSize().safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
      Spacer(Modifier.weight(1f))
      Text("+$credits", style = Typo.display(120f).monospacedDigits(), color = Palette.accent)
      Text("kredi hesabında.", style = Typo.display(30f), color = Palette.paper)
      Text("Bakiyen ${app.state?.balance ?: 0} kredi. Süresi dolmaz.", style = Typo.body(16f), color = Palette.muted)
      Spacer(Modifier.weight(1f))
      PillButton("Devam", Modifier.fillMaxWidth().padding(horizontal = 18.dp).padding(bottom = 12.dp), PillKind.Accent) { app.celebration = null }
    }
  }
}

private class Piece(val x: Float, val delay: Float, val dur: Float, val drift: Float, val spin: Float, val color: Color, val round: Boolean)

@Composable
private fun Confetti() {
  val context = LocalContext.current
  val reduce = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
  if (reduce) return
  val colors = listOf(0xFFFF5A36, 0xFFF4EFE8, 0xFFFFC94D, 0xFF9AD68B, 0xFF7FB7FF).map { Color(it) }
  val pieces = remember {
    List(90) {
      Piece(Random.nextFloat(), Random.nextFloat() * 0.7f, 1.8f + Random.nextFloat() * 1.8f, Random.nextFloat() * 160 - 80,
        Random.nextFloat() * 1400 - 700, colors.random(), Random.nextFloat() > 0.6f)
    }
  }
  var t by remember { mutableLongStateOf(0L) }
  LaunchedEffect(Unit) {
    val start = withFrameMillis { it }
    while (t < 5000) { t = withFrameMillis { it } - start }
  }
  Canvas(Modifier.fillMaxSize()) {
    val sec = t / 1000f
    val d = density
    for (p in pieces) {
      val k = (sec - p.delay) / p.dur
      if (k <= 0f || k >= 1f) continue
      val pt = Offset(p.x * size.width + p.drift * d * k, -20 * d + (size.height + 40 * d) * k)
      rotate(p.spin * k, pt) {
        val w = 8 * d; val h = (if (p.round) 8 else 12) * d
        val tl = Offset(pt.x - 4 * d, pt.y - 6 * d)
        val col = p.color.copy(alpha = 1 - k * 0.3f)
        if (p.round) drawOval(col, tl, Size(w, h)) else drawRect(col, tl, Size(w, h))
      }
    }
  }
}
