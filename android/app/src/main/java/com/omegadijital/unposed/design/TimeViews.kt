package com.omegadijital.unposed.design

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/** "Süre üründür": kalan zaman her yerde canlı. */
object Clock {
  fun string(remainingMs: Long): String {
    val s = maxOf(0L, remainingMs / 1000)
    return "%02d:%02d:%02d".format(s / 3600, (s / 60) % 60, s % 60)
  }
  fun fraction(until: Long, total: Long = 86_400_000L, now: Long = System.currentTimeMillis()): Float =
    ((until - now).toFloat() / total).coerceIn(0f, 1f)
}

/** Belirli aralıkla güncellenen "şimdi" (iOS TimelineView karşılığı). */
@Composable
fun rememberNow(periodMs: Long = 1000): Long {
  var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
  LaunchedEffect(periodMs) {
    while (true) {
      now = System.currentTimeMillis()
      delay(periodMs - (now % periodMs).coerceAtMost(periodMs - 1))
    }
  }
  return now
}

/** Sabit genişlikli rakamlar ("tnum"). */
fun TextStyle.monospacedDigits() = copy(fontFeatureSettings = "tnum")

@Composable
fun Countdown(until: Long, style: TextStyle, color: Color = Palette.paper, prefix: String = "", suffix: String = "", modifier: Modifier = Modifier) {
  val now = rememberNow()
  Text(prefix + Clock.string(until - now) + suffix, style = style.monospacedDigits(), color = color, modifier = modifier)
}

/** Kalan süre çemberi (prototip .ring). */
@Composable
fun LifeRing(until: Long, modifier: Modifier = Modifier, total: Long = 86_400_000L, lineWidth: Dp = 4.dp) {
  val now = rememberNow()
  val frac = Clock.fraction(until, total, now)
  Box(modifier.clearAndSetSemantics { }) {
    Canvas(Modifier.matchParentSize()) {
      val w = lineWidth.toPx()
      val inset = w / 2
      val sz = Size(size.width - w, size.height - w)
      drawArc(Palette.line, 0f, 360f, false, Offset(inset, inset), sz, style = Stroke(w))
      drawArc(Palette.accent, -90f, 360f * frac, false, Offset(inset, inset), sz, style = Stroke(w, cap = StrokeCap.Round))
    }
  }
}

