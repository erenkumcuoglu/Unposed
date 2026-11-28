package com.omegadijital.unposed.features.feed

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.animation.core.VectorConverter
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.FeedItem
import com.omegadijital.unposed.design.Clock
import com.omegadijital.unposed.design.Countdown
import com.omegadijital.unposed.design.Motion
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillContainer
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.RoundIconButton
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.rememberNow
import com.omegadijital.unposed.features.chats.ReportReasonsSheet
import kotlinx.coroutines.launch

data class ViewerRequest(val order: List<String>, val index: Int, val standalone: List<FeedItem> = emptyList())

/** Kare görüntüleyici (#12): tam ekran; sağa dokununca sonraki, sola dokununca önceki kare. Canlı geri sayım. */
@Composable
fun ViewerScreen(request: ViewerRequest, feed: FeedModel, onClose: () -> Unit) {
  val app = LocalApp.current
  val context = LocalContext.current
  val scope = rememberCoroutineScope()
  val order = request.order
  var index by remember { mutableIntStateOf(request.index) }
  var forward by remember { mutableStateOf(true) }
  var reporting by remember { mutableStateOf(false) }
  var confirmDelete by remember { mutableStateOf(false) }
  // Aşağı sürükleyince kapanma: kare parmağı izler, bırakınca ya kapanır ya yerine oturur (eşik 120 dp ya da hızlı fiske).
  val drag = remember { androidx.compose.animation.core.Animatable(androidx.compose.ui.geometry.Offset.Zero, androidx.compose.ui.geometry.Offset.VectorConverter) }
  val density = androidx.compose.ui.platform.LocalDensity.current

  fun item(i: Int): FeedItem? {
    val id = order.getOrNull(i) ?: return null
    return feed.items.firstOrNull { it.id == id } ?: request.standalone.firstOrNull { it.id == id }
  }

  BackHandler { onClose() }
  LaunchedEffect(Unit) {
    feed.adopt(request.standalone)
    item(index)?.takeIf { !it.isMine }?.let { app.scope.launch { Api.recordViews(listOf(it.id), opened = true) } }
    val prefs = context.getSharedPreferences("unposed", Context.MODE_PRIVATE)
    if (!prefs.getBoolean("viewer.hinted", false) && order.size > 1) {
      prefs.edit().putBoolean("viewer.hinted", true).apply()
      app.show("Sonraki kare için sağa, önceki için sola dokun.")
    }
  }

  fun step(d: Int) {
    val next = index + d
    if (next < 0) return
    if (next >= order.size) { onClose(); return }
    forward = d > 0
    index = next
    item(next)?.takeIf { !it.isMine }?.let { app.scope.launch { Api.recordViews(listOf(it.id), opened = true) } }
  }

  val current = item(index)
  val progress = (drag.value.y / with(density) { 400.dp.toPx() }).coerceIn(0f, 1f)
  BoxWithConstraints(
    Modifier.fillMaxSize().background(Palette.ink.copy(alpha = 1f - progress))
      .pointerInput(Unit) {
        val tracker = androidx.compose.ui.input.pointer.util.VelocityTracker()
        var vertical = false
        detectDragGestures(
          onDragStart = { tracker.resetTracking(); vertical = false },
          onDragEnd = {
            val v = tracker.calculateVelocity().y
            val close = drag.value.y > 120.dp.toPx() || v > 1600f
            scope.launch {
              if (close) { drag.animateTo(drag.value + androidx.compose.ui.geometry.Offset(0f, 300.dp.toPx()), tween(180)); onClose() }
              else drag.animateTo(androidx.compose.ui.geometry.Offset.Zero, androidx.compose.animation.core.spring(0.8f, 400f))
            }
          },
          onDragCancel = { scope.launch { drag.animateTo(androidx.compose.ui.geometry.Offset.Zero) } },
        ) { change, amount ->
          tracker.addPosition(change.uptimeMillis, change.position)
          val next = drag.value + amount
          // Yalnızca aşağı doğru, dikey ağırlıklı sürükleme.
          if (!vertical && next.y > 0 && kotlin.math.abs(next.y) > kotlin.math.abs(next.x)) vertical = true
          if (vertical) { change.consume(); scope.launch { drag.snapTo(androidx.compose.ui.geometry.Offset(next.x, maxOf(0f, next.y))) } }
        }
      },
  ) {
    val width = constraints.maxWidth
    val dragged = Modifier.graphicsLayer {
      translationX = drag.value.x * 0.4f; translationY = drag.value.y
      val sc = 1f - progress * 0.25f; scaleX = sc; scaleY = sc
      clip = drag.value != androidx.compose.ui.geometry.Offset.Zero
      shape = androidx.compose.foundation.shape.RoundedCornerShape(28.dp)
    }
    AnimatedContent(
      targetState = index,
      modifier = dragged,
      transitionSpec = {
        slideInHorizontally(tween(450, easing = Motion.easing)) { if (forward) it else -it } togetherWith fadeOut(tween(300))
      },
      label = "viewer",
    ) { i ->
      val c = item(i)
      Box(Modifier.fillMaxSize()) {
        if (c != null) RemoteImage(c.path, Modifier.fillMaxSize(), placeholder = c.thumbPath)
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.85f))))
      }
    }
    // Dokunma alanı: sol üçte bir geri, kalanı ileri.
    Box(Modifier.fillMaxSize().pointerInput(width) { detectTapGestures { p -> step(if (p.x < width / 3f) -1 else 1) } })
    if (current != null) {
      Column(Modifier.fillMaxSize().graphicsLayer { translationX = drag.value.x * 0.4f; translationY = drag.value.y; alpha = (1f - progress * 2f).coerceAtLeast(0f) }.safeDrawingPadding().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 20.dp)) {
        Segments(order.size, index, current.expiresAt)
        Row(Modifier.padding(top = 10.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
          Countdown(current.expiresAt, Typo.body(13.5f, FontWeight.SemiBold).copy(shadow = androidx.compose.ui.graphics.Shadow(Color.Black.copy(alpha = 0.6f), blurRadius = 12f)), suffix = " sonra kaybolur", modifier = Modifier.weight(1f))
          if (!current.isMine) {
            var menu by remember { mutableStateOf(false) }
            Box {
              RoundIconButton(Icons.Outlined.Flag, "Raporla veya engelle") { menu = true }
              DropdownMenu(menu, { menu = false }, containerColor = Palette.raised) {
                DropdownMenuItem({ Text("Bu kareyi raporla", color = Palette.paper) }, { menu = false; reporting = true })
                DropdownMenuItem({ Text("Bu kişiyi engelle", color = Palette.danger) }, {
                  menu = false
                  scope.launch {
                    try {
                      Api.block(current.userId)
                      feed.remove(current.userId)
                      onClose()
                      app.show("${current.displayName} engellendi. Artık birbirinizi görmezsiniz.")
                      app.revision += 1
                    } catch (e: Throwable) { app.show(AppError.from(e).description) }
                  }
                })
              }
            }
          }
          if (current.isMine) RoundIconButton(Icons.Outlined.Delete, "Kareyi sil") { confirmDelete = true }
          RoundIconButton(Icons.Outlined.Close, "Kapat") { onClose() }
        }
        com.omegadijital.unposed.core.Mood.of(current.mood)?.let {
          com.omegadijital.unposed.features.camera.MoodSticker(it, Modifier.padding(top = 16.dp))
        }
        Spacer(Modifier.weight(1f))
        current.note?.let {
          // Fotoğraf üstünde: paper metin, arkasında koyu geçiş (marka rehberi).
          Text(
            "“$it”", style = Typo.body(16f, FontWeight.Medium).copy(shadow = androidx.compose.ui.graphics.Shadow(Color.Black.copy(alpha = 0.6f), blurRadius = 12f)),
            color = Palette.paper, modifier = Modifier.padding(bottom = 10.dp),
          )
        }
        Text("${current.displayName}, ${current.age}", style = Typo.display(34f), color = Palette.paper, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Text(
          "${current.cityName} · ${current.likeCount} beğeni", style = Typo.body(15f), color = Palette.paper.copy(alpha = 0.85f),
          modifier = Modifier.padding(top = 4.dp, bottom = 18.dp),
        )
        if (!current.isMine) {
          Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PillButton(if (current.isMatch) "Sohbete git" else "Mesaj at", Modifier.weight(1f), PillKind.Ghost) { app.openChat(current.userId) }
            PillContainer(
              Modifier.width(56.dp).semantics { contentDescription = if (current.likedByMe) "Beğeniyi geri al" else "Beğen" },
              PillKind.Accent, onClick = { scope.launch { feed.toggleLike(current.id, app) } },
            ) {
              Icon(if (current.likedByMe) Icons.Filled.Favorite else Icons.Outlined.FavoriteBorder, null, tint = Palette.accentInk)
            }
          }
        }
      }
    }
  }
  if (confirmDelete) com.omegadijital.unposed.features.camera.DeletePhotoDialog({ confirmDelete = false }) { onClose() }
  if (reporting && current != null) {
    ReportReasonsSheet("Raporlar ekibimize gider. Eşiği aşan kareler öncelikle incelenir.", onDismiss = { reporting = false }) { r ->
      app.scope.launch {
        try { Api.report(current.id, r); app.show("Rapor alındı. Teşekkürler, inceleyeceğiz.") } catch (e: Throwable) { app.show(AppError.from(e).description) }
      }
      reporting = false; onClose()
    }
  }
}

/** En fazla 7 bölümlük pencere; geçerli bölüm kalan süreyle dolar. */
@Composable
private fun Segments(n: Int, index: Int, expiresAt: Long) {
  val now = rememberNow()
  val a = maxOf(0, minOf(index - 3, n - 7)); val b = minOf(n, a + 7)
  Row(Modifier.fillMaxWidth().clearAndSetSemantics { }, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
    for (i in a until b) {
      Box(Modifier.weight(1f).height(3.dp).clip(CircleShape).background(Color.White.copy(alpha = if (i < index) 0.75f else 0.28f))) {
        if (i == index) Box(Modifier.fillMaxHeight().fillMaxWidth(Clock.fraction(expiresAt, now = now)).background(Palette.paper))
      }
    }
  }
}
