package com.omegadijital.unposed.features

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.Backend
import com.omegadijital.unposed.design.GlassTabBar
import com.omegadijital.unposed.design.MainTab
import com.omegadijital.unposed.design.Motion
import com.omegadijital.unposed.features.chats.ChatScreen
import com.omegadijital.unposed.features.chats.ChatsScreen
import com.omegadijital.unposed.features.feed.FeedModel
import com.omegadijital.unposed.features.feed.FeedScreen
import com.omegadijital.unposed.features.feed.ViewerRequest
import com.omegadijital.unposed.features.feed.ViewerScreen
import com.omegadijital.unposed.features.profile.ProfileScreen
import com.omegadijital.unposed.features.reach.ReachScreen
import io.github.jan.supabase.realtime.PostgresAction
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.postgresChangeFlow
import io.github.jan.supabase.realtime.realtime
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.filterNotNull
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.launch

/** Ana kabuk: dört bölüm ve yüzen alt bar. Görüntüleyici ve sohbet bunun üstünde tam ekran açılır. */
@Composable
fun MainScreen() {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var tab by rememberSaveable { mutableStateOf(MainTab.Feed) }
  val feed = remember { FeedModel() }
  var viewer by remember { mutableStateOf<ViewerRequest?>(null) }
  var reachBadge by remember { mutableIntStateOf(0) }
  var chat by remember { mutableStateOf<String?>(null) }

  Box(Modifier.fillMaxSize()) {
    Box(Modifier.fillMaxSize().statusBarsPadding()) {
      when (tab) {
        MainTab.Feed -> FeedScreen(feed) { order, start ->
          viewer = ViewerRequest(order.map { it.id }, order.indexOf(start).coerceAtLeast(0))
        }
        MainTab.Reach -> ReachScreen({ reachBadge = it }) { viewer = it }
        MainTab.Chats -> ChatsScreen { tab = MainTab.Reach }
        MainTab.Profile -> ProfileScreen()
      }
    }
    GlassTabBar(
      tab, reachBadge, app.state?.unread ?: 0, { tab = it }, { app.cameraOpen = true },
      Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 6.dp),
    )

    AnimatedVisibility(viewer != null, enter = fadeIn(Motion.ease(300)), exit = fadeOut(Motion.ease(250))) {
      val r = remember { viewer }
      val req = viewer ?: r
      if (req != null) ViewerScreen(req, feed) { viewer = null }
    }
    AnimatedVisibility(
      chat != null,
      enter = slideInHorizontally(Motion.ease(400)) { it }, exit = slideOutHorizontally(Motion.ease(350)) { it },
    ) {
      val last = remember { chat }
      val id = chat ?: last
      if (id != null) ChatScreen(id) { chat = null; app.chatRevision += 1 }
    }
  }

  LaunchedEffect(app.requestedTab) {
    app.requestedTab?.let { viewer = null; tab = it; app.requestedTab = null }
  }
  // İsteği sıfırlamak anahtarı değiştirir; LaunchedEffect(app.chatRequest) bekleyen açılışı iptal ederdi.
  LaunchedEffect(Unit) {
    snapshotFlow { app.chatRequest }.filterNotNull().collect { u ->
      app.chatRequest = null
      if (viewer != null) { viewer = null; delay(350) }
      chat = u
    }
  }
  // Rozetler: Erişim'de seni beğenenler, Sohbet'te okunmamışlar (my_state).
  LaunchedEffect(app.revision) { runCatching { Api.reach() }.getOrNull()?.let { reachBadge = it.likers.size } }
  LaunchedEffect(app.chatRevision) {
    runCatching { Api.myState() }.getOrNull()?.let { s -> if (s.unread != app.state?.unread) app.apply(s) }
  }
  // Gerçek zamanlı: kullanıcının sohbetlerinde değişiklik olunca liste ve rozet yenilenir. Satırları RLS süzer.
  LaunchedEffect(Unit) {
    val channel = Backend.client.channel("my-conversations")
    val changes = channel.postgresChangeFlow<PostgresAction>("public") { table = "conversations" }
    scope.launch { changes.collect { app.chatRevision += 1 } }
    runCatching { channel.subscribe() }
    try { kotlinx.coroutines.awaitCancellation() } finally {
      app.scope.launch { runCatching { channel.unsubscribe(); Backend.client.realtime.removeChannel(channel) } }
    }
  }
}
