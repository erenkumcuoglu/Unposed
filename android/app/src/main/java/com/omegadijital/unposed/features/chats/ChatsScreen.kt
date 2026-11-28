package com.omegadijital.unposed.features.chats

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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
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
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.ConversationSummary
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
import kotlinx.coroutines.launch

/** Sohbet listesi: her sohbette kalan süre çemberi, canlı sayaç, son mesaj ve okunmamış sayısı. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatsScreen(showLikers: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var list by remember { mutableStateOf<List<ConversationSummary>?>(null) }
  var refreshing by remember { mutableStateOf(false) }
  suspend fun load() { runCatching { Api.conversations() }.getOrNull()?.let { list = it } }
  LaunchedEffect(app.chatRevision, app.revision) { load() }

  Column(Modifier.fillMaxSize()) {
    SectionHeader("Sohbet")
    PullToRefreshBox(refreshing, { scope.launch { refreshing = true; load(); refreshing = false } }) {
      Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        if (list?.isEmpty() == true) {
          EmptyCard("Henüz sohbet yok.", "Seni beğenen birini sen de beğenirsen sohbet açılır.", Modifier.padding(horizontal = 18.dp)) {
            PillButton("Seni beğenenlere bak", kind = PillKind.Ghost, height = 46.dp, onClick = showLikers)
          }
        }
        list.orEmpty().forEach { c -> ConversationRow(c) { app.openChat(c.otherId) } }
        Spacer(Modifier.height(120.dp))
      }
    }
  }
}

@Composable
private fun ConversationRow(c: ConversationSummary, onClick: () -> Unit) {
  Row(
    Modifier.fillMaxWidth().clickable(onClick = onClick).semantics(mergeDescendants = true) {}
      .padding(horizontal = 18.dp, vertical = 10.dp),
    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
  ) {
    Box(Modifier.size(58.dp), contentAlignment = Alignment.Center) {
      LifeRing(c.expiresAt, Modifier.fillMaxSize())
      Box(Modifier.size(46.dp).clip(CircleShape).background(Palette.raised)) {
        c.thumbPath?.let { RemoteImage(it, Modifier.fillMaxSize()) }
      }
    }
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
      Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(c.displayName, style = Typo.body(15f, FontWeight.SemiBold), color = Palette.paper, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (c.incomingRequest) {
          Text(
            "Eşleşmeden", style = Typo.body(10.5f, FontWeight.SemiBold), color = Palette.accent,
            modifier = Modifier.border(1.dp, Palette.accent.copy(alpha = 0.6f), CircleShape).padding(horizontal = 6.dp, vertical = 2.dp),
          )
        }
      }
      Text(
        subtitle(c), style = Typo.body(13f, if (c.unread > 0) FontWeight.SemiBold else FontWeight.Normal),
        color = if (c.unread > 0) Palette.paper else Palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis,
      )
    }
    Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
      Countdown(c.expiresAt, Typo.display(13f, tracking = 0f), Palette.accent)
      if (c.unread > 0) {
        Box(
          Modifier.widthIn(min = 20.dp).heightIn(min = 20.dp).clip(CircleShape).background(Palette.accent).padding(horizontal = 6.dp),
          contentAlignment = Alignment.Center,
        ) { Text("${c.unread}", style = Typo.body(12f, FontWeight.Bold).monospacedDigits(), color = Palette.accentInk) }
      }
    }
  }
}

private fun subtitle(c: ConversationSummary): String {
  val last = c.lastMessage ?: return "Eşleştiniz. İlk mesajı sen yaz."
  if (c.awaitingReply) return "Yanıt bekleniyor"
  return (if (c.lastMine == true) "Sen: " else "") + last
}
