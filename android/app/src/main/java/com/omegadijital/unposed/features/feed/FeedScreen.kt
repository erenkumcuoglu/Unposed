package com.omegadijital.unposed.features.feed

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.FilterList
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.PaywallContext
import com.omegadijital.unposed.core.FeedItem
import com.omegadijital.unposed.design.Chip
import com.omegadijital.unposed.design.Clock
import com.omegadijital.unposed.design.CreditChip
import com.omegadijital.unposed.design.EmptyCard
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.Wordmark
import com.omegadijital.unposed.design.monospacedDigits
import com.omegadijital.unposed.design.rememberNow
import com.omegadijital.unposed.features.credits.CitySheet
import com.omegadijital.unposed.features.credits.FilterSheet
import kotlinx.coroutines.launch

/** Akış: şehir bazlı, beğeni sıralı ızgara (#11). İlk kare 2×2, her karede kalan süre çizgisi ve süre azaldıkça solma. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FeedScreen(feed: FeedModel, open: (order: List<FeedItem>, start: FeedItem) -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var citySheet by remember { mutableStateOf(false) }
  var filterSheet by remember { mutableStateOf(false) }
  var refreshing by remember { mutableStateOf(false) }
  val now = rememberNow(30_000)
  val filterOn = app.state?.filter?.let { it.until > now && it.gender != "all" } ?: false
  val cityName = app.profile?.feedCity?.name ?: app.profile?.homeCity?.name ?: ""
  val others = feed.items.filter { !it.isMine }

  LaunchedEffect(app.revision) { feed.load(app) }

  Column(Modifier.fillMaxSize()) {
    Row(
      Modifier.fillMaxWidth().padding(start = 18.dp, end = 18.dp, top = 8.dp, bottom = 12.dp),
      verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
      Wordmark(26f, Modifier.weight(1f))
      Chip(label = "Şehri değiştir, şu an $cityName", onClick = { citySheet = true }) {
        Icon(Icons.Outlined.Place, null, Modifier.size(16.dp)); Text(cityName, maxLines = 1)
      }
      Chip(live = filterOn, iconOnly = true, label = if (filterOn) "Filtre açık, değiştir" else "Filtrele", onClick = { filterSheet = true }) {
        Icon(Icons.Outlined.FilterList, null, Modifier.size(18.dp))
      }
      CreditChip(app.state?.balance ?: 0) { app.paywall = PaywallContext.General }
    }

    PullToRefreshBox(refreshing, { scope.launch { refreshing = true; feed.load(app); refreshing = false } }, Modifier.fillMaxSize()) {
      Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        if (app.activePhoto == null) {
          Row(
            Modifier.padding(horizontal = 18.dp).padding(bottom = 12.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp))
              .background(Palette.surface).border(1.dp, Palette.line, RoundedCornerShape(16.dp))
              .clickable { app.cameraOpen = true }.padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
          ) {
            Icon(Icons.Outlined.CameraAlt, null, tint = Palette.accent, modifier = Modifier.size(22.dp))
            Text(
              buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append("Şu an yayında karen yok.") }
                append(" Akışı görebilirsin; beğenmek için bir kare paylaş.")
              },
              style = Typo.body(13.5f), color = Palette.paper,
            )
          }
        }
        if (feed.items.isNotEmpty()) {
          Mosaic(gap = 3.dp, modifier = Modifier.padding(horizontal = 3.dp)) {
            feed.items.forEach { item ->
              FeedTile(item, Modifier.clickable { open(feed.items.toList(), item) }
                .semantics { contentDescription = "${item.displayName}, ${item.age}, ${item.likeCount} beğeni" })
            }
          }
        }
        if (feed.loaded && others.isEmpty()) {
          EmptyCard(
            "$cityName akışında şu an kare yok.", "Filtreni gevşet ya da başka bir şehre bak.",
            Modifier.padding(horizontal = 15.dp).padding(top = 12.dp),
          ) { PillButton("Şehri değiştir", kind = PillKind.Ghost, height = 46.dp) { citySheet = true } }
        }
        Spacer(Modifier.height(110.dp))
      }
    }
  }
  if (citySheet) CitySheet { citySheet = false }
  if (filterSheet) FilterSheet { filterSheet = false }
}

@Composable
fun FeedTile(item: FeedItem, modifier: Modifier = Modifier) {
  val now = rememberNow(30_000)
  val left = Clock.fraction(item.expiresAt, now = now)
  val shape = RoundedCornerShape(6.dp)
  Box(modifier.clip(shape).then(if (item.isMine) Modifier.border(2.dp, Palette.accent, shape) else Modifier)) {
    RemoteImage(item.thumbPath, Modifier.fillMaxSize(), saturation = 0.3f + 0.7f * left)
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.54f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.7f))))
    Row(
      Modifier.align(Alignment.BottomStart).padding(start = 8.dp, bottom = 9.dp),
      verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
      Icon(Icons.Filled.Favorite, null, tint = Palette.paper, modifier = Modifier.size(12.dp))
      Text("${item.likeCount}", style = Typo.body(12.5f, FontWeight.SemiBold).monospacedDigits(), color = Palette.paper)
    }
    Box(Modifier.align(Alignment.BottomStart).fillMaxWidth(left).height(3.dp).background(Palette.paper))
    com.omegadijital.unposed.core.Mood.of(item.mood)?.let {
      com.omegadijital.unposed.features.camera.MoodSticker(it, Modifier.align(Alignment.TopEnd).padding(6.dp), compact = true)
    }
    if (item.boosted) {
      Text(
        "Öne çıkarıldı", style = Typo.body(10.5f, FontWeight.SemiBold), color = Palette.accentInk,
        modifier = Modifier.padding(6.dp).clip(CircleShape).background(Palette.accent).padding(horizontal = 7.dp, vertical = 3.dp),
      )
    }
  }
}

/** Prototipteki ızgara: ilk öğe 2×2, sonrakiler 3 sütunda 3:4. */
@Composable
fun Mosaic(gap: Dp, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
  Layout(content, modifier) { measurables, constraints ->
    val width = constraints.maxWidth
    val g = gap.roundToPx()
    val col = (width - g * 2) / 3f
    val h = col * 4 / 3
    val rects = measurables.indices.map { k ->
      when (k) {
        0 -> floatArrayOf(0f, 0f, col * 2 + g, h * 2 + g)
        1, 2 -> floatArrayOf((col + g) * 2, (k - 1) * (h + g), col, h)
        else -> { val j = k - 3; floatArrayOf((j % 3) * (col + g), (2 + j / 3) * (h + g), col, h) }
      }
    }
    val placeables = measurables.mapIndexed { i, m ->
      val r = rects[i]
      m.measure(Constraints.fixed(r[2].toInt(), r[3].toInt()))
    }
    val height = rects.maxOfOrNull { it[1] + it[3] }?.toInt() ?: 0
    layout(width, height) { placeables.forEachIndexed { i, p -> p.place(rects[i][0].toInt(), rects[i][1].toInt()) } }
  }
}
