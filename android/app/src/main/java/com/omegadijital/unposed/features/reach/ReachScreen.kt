package com.omegadijital.unposed.features.reach

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.TouchApp
import androidx.compose.material.icons.outlined.Visibility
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.FeedItem
import com.omegadijital.unposed.core.Reach
import com.omegadijital.unposed.design.Countdown
import com.omegadijital.unposed.design.EmptyCard
import com.omegadijital.unposed.design.LifeRing
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.SectionHeader
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.monospacedDigits
import com.omegadijital.unposed.features.feed.RemoteImage
import com.omegadijital.unposed.features.feed.ViewerRequest
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Locale

/** Erişim (#13): karenin kalan süresi, gören / açan / beğenen sayıları ve seni beğenenler. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReachScreen(onBadge: (Int) -> Unit, open: (ViewerRequest) -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var reach by remember { mutableStateOf<Reach?>(null) }
  var refreshing by remember { mutableStateOf(false) }

  suspend fun load() { runCatching { Api.reach() }.getOrNull()?.let { reach = it; onBadge(it.likers.size) } }
  LaunchedEffect(app.revision) { load() }

  Column(Modifier.fillMaxSize()) {
    SectionHeader("Erişim")
    PullToRefreshBox(refreshing, { scope.launch { refreshing = true; load(); refreshing = false } }) {
      Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        val s = reach?.photo
        if (s != null) {
          Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp).padding(top = 6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Box(Modifier.size(196.dp), contentAlignment = Alignment.Center) {
              LifeRing(s.expiresAt, Modifier.fillMaxSize(), lineWidth = 3.dp)
              Box(Modifier.fillMaxSize().padding(14.dp).clip(CircleShape)) {
                RemoteImage(s.thumbPath, Modifier.fillMaxSize())
                Box(Modifier.fillMaxSize().background(Palette.ink.copy(alpha = 0.58f)))
              }
              Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Countdown(s.expiresAt, Typo.display(34f))
                Text("sonra kaybolur", style = Typo.body(12.5f), color = Palette.paper.copy(alpha = 0.8f))
              }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
              Stat(Icons.Outlined.Visibility, s.seen, "Gören", false, Modifier.weight(1f))
              Stat(Icons.Outlined.TouchApp, s.opened, "Açan", false, Modifier.weight(1f))
              Stat(Icons.Filled.Favorite, s.likes, "Beğenen", true, Modifier.weight(1f))
            }
          }
        } else if (reach != null) {
          EmptyCard(
            "Erişim için bir kare gerek.", "Kaç kişinin gördüğünü, açtığını ve beğendiğini burada izlersin.",
            Modifier.padding(horizontal = 18.dp),
          ) { PillButton("İlk kareni çek", kind = PillKind.Accent, height = 46.dp) { app.cameraOpen = true } }
        }
        Text(
          "Seni beğenenler", style = Typo.display(20f), color = Palette.paper,
          modifier = Modifier.fillMaxWidth().padding(start = 18.dp, end = 18.dp, top = 26.dp, bottom = 10.dp),
        )
        val likers = reach?.likers.orEmpty()
        if (likers.isEmpty()) {
          Text(
            "Şimdilik yeni beğeni yok. Karen yükseldikçe burası dolar.", style = Typo.body(14f), color = Palette.muted,
            modifier = Modifier.padding(horizontal = 18.dp),
          )
        } else {
          Column(Modifier.padding(horizontal = 18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            likers.chunked(3).forEach { row ->
              Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { l ->
                  Column(
                    Modifier.weight(1f).clickable(enabled = l.photo != null) { openLiker(l, likers, open) },
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                  ) {
                    val p = l.photo
                    Box(Modifier.fillMaxWidth().aspectRatio(3f / 4f).clip(RoundedCornerShape(14.dp)).background(Palette.raised)) {
                      if (p != null) RemoteImage(p.thumbPath, Modifier.fillMaxSize())
                    }
                    Text("${l.displayName}, ${l.age}", style = Typo.body(13f, FontWeight.Medium), color = Palette.paper, maxLines = 1)
                  }
                }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
              }
            }
          }
        }
        Spacer(Modifier.height(120.dp))
      }
    }
  }
}

@Composable
private fun Stat(icon: ImageVector, n: Int, label: String, accent: Boolean, modifier: Modifier) {
  Row(
    modifier.heightIn(min = 52.dp).clip(CircleShape).background(Palette.surface).border(1.dp, Palette.line, CircleShape)
      .clearAndSetSemantics { contentDescription = "$label: $n" },
    horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
  ) {
    Icon(icon, null, tint = if (accent) Palette.accent else Palette.muted, modifier = Modifier.size(19.dp))
    Text(NumberFormat.getIntegerInstance(Locale("tr", "TR")).format(n), style = Typo.display(19f).monospacedDigits(), color = Palette.paper)
  }
}

/** Beğenenin karesini görüntüleyicide açar; beğenirsen eşleşme açılır. */
private fun openLiker(l: Reach.Liker, all: List<Reach.Liker>, open: (ViewerRequest) -> Unit) {
  val items = all.mapNotNull { x ->
    val p = x.photo ?: return@mapNotNull null
    FeedItem(
      photoId = p.id, userId = x.userId, displayName = x.displayName, age = x.age, cityName = p.cityName,
      likeCount = p.likeCount, likedByMe = false, isMine = false, isMatch = false, boosted = false,
      createdAt = p.expiresAt - 86_400_000L, expiresAt = p.expiresAt, path = p.path, thumbPath = p.thumbPath,
    )
  }
  val i = items.indexOfFirst { it.userId == l.userId }.takeIf { it >= 0 } ?: return
  open(ViewerRequest(items.map { it.id }, i, items))
}
