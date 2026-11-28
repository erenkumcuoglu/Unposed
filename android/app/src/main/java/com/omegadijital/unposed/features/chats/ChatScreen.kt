package com.omegadijital.unposed.features.chats

import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.PaywallContext
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.Backend
import com.omegadijital.unposed.core.ChatInfo
import com.omegadijital.unposed.core.ChatMessage
import com.omegadijital.unposed.core.MediaStore
import com.omegadijital.unposed.design.Countdown
import com.omegadijital.unposed.design.Divider
import com.omegadijital.unposed.design.LifeRing
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.RoundIconButton
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.features.camera.CameraScreen
import com.omegadijital.unposed.features.camera.FramePipeline
import com.omegadijital.unposed.features.feed.RemoteImage
import io.github.jan.supabase.realtime.PostgresAction
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.postgresChangeFlow
import io.github.jan.supabase.realtime.realtime
import io.github.jan.supabase.postgrest.query.filter.FilterOperator
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Sohbet (#14): gerçek zamanlı yazı ve anlık fotoğraf. Video yok. Her mesaj sayacı 24 saate döndürür.
 * Eşleşmeden mesaj: yanıt gelene kadar tek mesaj, ilk mesajda fotoğraf yok. Kota ve bedeller sunucuda.
 */
@Composable
fun ChatScreen(otherId: String, onClose: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var info by remember { mutableStateOf<ChatInfo?>(null) }
  val messages = remember { mutableStateListOf<ChatMessage>() }
  var text by remember { mutableStateOf("") }
  var sending by remember { mutableStateOf(false) }
  var camera by remember { mutableStateOf(false) }
  var reporting by remember { mutableStateOf(false) }
  var failed by remember { mutableStateOf(false) }
  val listState = rememberLazyListState()
  val cfg = app.config
  val waiting = info?.awaitingReply == true
  /** Fotoğraf yalnızca açık ve yanıt beklemeyen sohbette. */
  val canPhoto = (info?.isOpen ?: false) && !waiting && info?.incomingRequest == false

  // open_chat ve chat_messages okundu işaretini yazar; bu da sohbet satırında UPDATE olayı doğurur.
  // Kendi okumamızın olayına yeniden yüklemeyle karşılık vermemek için kısa bir süre olayları yok sayarız (döngü önlemi).
  val lastRead = remember { longArrayOf(0L) }
  suspend fun load() {
    try {
      lastRead[0] = System.currentTimeMillis()
      val i = Api.openChat(otherId)
      info = i
      val c = i.conversationId
      val pending = messages.filter { it.pending }
      val list = if (c != null) Api.messages(c) else emptyList()
      messages.clear(); messages.addAll(list); messages.addAll(pending.filter { p -> list.none { it.id == p.id } })
    } catch (e: Throwable) {
      val err = AppError.from(e)
      if (err is AppError.Cancelled) return
      if (!failed) { failed = true; app.show(err.description) }
      if (err.code == "user_unavailable") onClose()
    }
  }

  fun handle(e: Throwable, firstMessage: Boolean) {
    val err = AppError.from(e)
    if (err.code == "insufficient_credits") {
      app.paywall = if (firstMessage) PaywallContext.First else PaywallContext.Message
      app.scope.launch { app.refreshQuietly() }
    } else app.show(err.description)
  }

  suspend fun sendText() {
    val body = text.trim()
    val i = info ?: return
    if (body.isEmpty() || sending) return
    sending = true
    val id = UUID.randomUUID().toString()
    messages.add(ChatMessage(id, mine = true, body = body, createdAt = System.currentTimeMillis(), pending = true))
    text = ""
    try {
      val r = Api.send(id, otherId, body, withMedia = false)
      app.apply(r.state)
      load()
    } catch (e: Throwable) {
      messages.removeAll { it.id == id }
      text = body
      handle(e, firstMessage = !i.isOpen)
    }
    sending = false
  }

  suspend fun sendPhoto(shot: FramePipeline.Output) {
    val me = app.profile?.id ?: return
    val id = UUID.randomUUID().toString()
    try {
      val path = Api.uploadChatPhoto(id, me, shot.full)
      MediaStore.store(shot.preview, path)
      val r = Api.send(id, otherId, null, withMedia = true)
      app.apply(r.state)
      load()
    } catch (e: Throwable) {
      val err = AppError.from(e)
      if (err.code == "insufficient_credits") camera = false
      handle(e, firstMessage = false)
      throw err
    }
  }

  BackHandler(!camera) { onClose() }
  LaunchedEffect(Unit) { load() }
  LaunchedEffect(messages.size) { if (messages.isNotEmpty()) listState.animateScrollToItem(messages.size + 1) }

  // Uygulamaya dönünce yenile
  val lifecycle = LocalLifecycleOwner.current
  DisposableEffect(lifecycle) {
    val obs = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_RESUME) scope.launch { load() } }
    lifecycle.lifecycle.addObserver(obs)
    onDispose { lifecycle.lifecycle.removeObserver(obs) }
  }

  // Gerçek zamanlı: bu sohbete yeni mesaj ya da sohbette değişiklik gelince yeniden yükle.
  val conversationId = info?.conversationId
  DisposableEffect(conversationId) {
    if (conversationId == null) return@DisposableEffect onDispose { }
    val channel = Backend.client.channel("chat-$conversationId")
    val inserts = channel.postgresChangeFlow<PostgresAction.Insert>("public") {
      table = "messages"; filter("conversation_id", FilterOperator.EQ, conversationId)
    }
    val updates = channel.postgresChangeFlow<PostgresAction.Update>("public") {
      table = "conversations"; filter("id", FilterOperator.EQ, conversationId)
    }
    val j1 = inserts.onEach { load() }.launchIn(scope)
    val j2 = updates.onEach {
      if (System.currentTimeMillis() - lastRead[0] < 2500) return@onEach
      lastRead[0] = System.currentTimeMillis()
      runCatching { Api.openChat(otherId) }.getOrNull()?.let { info = it }
    }.launchIn(scope)
    scope.launch { runCatching { channel.subscribe() } }
    onDispose {
      j1.cancel(); j2.cancel()
      app.scope.launch { runCatching { channel.unsubscribe(); Backend.client.realtime.removeChannel(channel) } }
    }
  }

  Column(Modifier.fillMaxSize().background(Palette.ink).safeDrawingPadding().imePadding()) {
    // Başlık
    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
      RoundIconButton(Icons.AutoMirrored.Outlined.ArrowBack, "Geri", plain = true) { onClose() }
      Box(Modifier.size(46.dp), contentAlignment = Alignment.Center) {
        val e = info?.expiresAt
        if (e != null) LifeRing(e, Modifier.fillMaxSize(), lineWidth = 3.dp)
        else Box(Modifier.fillMaxSize().border(3.dp, Palette.line, CircleShape))
        Box(Modifier.fillMaxSize().padding(5.dp).clip(CircleShape).background(Palette.raised)) {
          info?.thumbPath?.let { RemoteImage(it, Modifier.fillMaxSize()) }
        }
      }
      Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
        Text(info?.let { "${it.displayName}, ${it.age}" } ?: " ", style = Typo.body(16f, FontWeight.SemiBold), color = Palette.paper, maxLines = 1)
        val e = info?.expiresAt
        if (e != null) Countdown(e, Typo.body(12.5f, FontWeight.Medium), Palette.accent, suffix = " kaldı")
        else Text("Henüz sohbet yok", style = Typo.body(12.5f), color = Palette.muted)
      }
      var menu by remember { mutableStateOf(false) }
      Box {
        RoundIconButton(Icons.Outlined.Flag, "Raporla veya engelle", plain = true) { menu = true }
        DropdownMenu(menu, { menu = false }, containerColor = Palette.raised) {
          DropdownMenuItem({ Text("Raporla", color = Palette.paper) }, { menu = false; reporting = true })
          DropdownMenuItem({ Text("Engelle", color = Palette.danger) }, {
            menu = false
            scope.launch {
              try {
                Api.block(otherId)
                onClose()
                app.show("${info?.displayName ?: "Kişi"} engellendi. Artık birbirinizi görmezsiniz.")
                app.revision += 1
              } catch (e: Throwable) { app.show(AppError.from(e).description) }
            }
          })
        }
      }
    }
    Divider()

    LazyColumn(Modifier.weight(1f).fillMaxWidth(), state = listState, contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
      item(key = "intro") { info?.let { Note(intro(it), Modifier.padding(bottom = 6.dp)) } }
      items(messages, key = { it.id }) { m -> Bubble(m) }
      item(key = "end") {
        val i = info
        if (waiting && i != null && messages.any { it.mine }) Note("Mesajın iletildi. ${i.displayName} yanıtlarsa sohbet açılır.", Modifier.padding(top = 6.dp))
      }
    }

    // Kota (prototip .quota)
    info?.let { i ->
      Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        val st = Typo.body(12.5f)
        val left = app.state?.freeMessagesLeft
        when {
          !i.isOpen || waiting -> {
            Text("Eşleşmeden mesaj", style = st, color = Palette.muted, modifier = Modifier.weight(1f))
            Text("${cfg.cost("cost_first_message")} kredi", style = Typo.body(12.5f, FontWeight.SemiBold), color = Palette.accent)
          }
          left != null && left > 0 -> {
            Text("Bugünkü ücretsiz mesajların", style = st, color = Palette.muted, modifier = Modifier.weight(1f))
            Row(Modifier.semantics { contentDescription = "$left ücretsiz mesaj kaldı" }, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
              repeat(maxOf(cfg.cost("free_messages_per_day"), left)) { k ->
                Box(Modifier.size(7.dp).clip(CircleShape).background(if (k < left) Palette.accent else Palette.line))
              }
            }
          }
          else -> {
            Text("Ücretsiz hakkın bitti, gece yenilenir", style = st, color = Palette.muted, modifier = Modifier.weight(1f))
            Text("mesaj başı ${cfg.cost("cost_message")} kredi", style = Typo.body(12.5f, FontWeight.SemiBold), color = Palette.accent)
          }
        }
      }
    }

    // Yazma alanı
    Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 4.dp, bottom = 8.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Box(
        Modifier.size(44.dp).alpha(if (canPhoto) 1f else 0.4f).clip(CircleShape).background(Palette.raised)
          .clickable(enabled = canPhoto, role = Role.Button) { camera = true }.semantics { contentDescription = "Anlık fotoğraf gönder" },
        contentAlignment = Alignment.Center,
      ) { Icon(Icons.Outlined.CameraAlt, null, tint = Palette.paper, modifier = Modifier.size(20.dp)) }
      val shape = RoundedCornerShape(22.dp)
      BasicTextField(
        value = text, onValueChange = { text = it.take(400) },
        enabled = !waiting && info != null,
        textStyle = Typo.body(16f).copy(color = Palette.paper),
        cursorBrush = SolidColor(Palette.accent),
        maxLines = 4,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Send),
        keyboardActions = KeyboardActions(onSend = { scope.launch { sendText() } }),
        modifier = Modifier.weight(1f),
        decorationBox = { inner ->
          Box(
            Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(shape).background(Palette.surface).border(1.dp, Palette.line, shape)
              .padding(horizontal = 16.dp, vertical = 11.dp),
            contentAlignment = Alignment.CenterStart,
          ) {
            if (text.isEmpty()) Text(if (waiting) "Yanıt bekleniyor" else "Bir şey yaz", style = Typo.body(16f), color = Palette.placeholder)
            inner()
          }
        },
      )
      val canSend = !sending && !waiting && text.isNotBlank()
      Box(
        Modifier.size(44.dp).alpha(if (canSend) 1f else 0.45f).clip(CircleShape).background(Palette.accent)
          .clickable(enabled = canSend, role = Role.Button) { scope.launch { sendText() } }.semantics { contentDescription = "Gönder" },
        contentAlignment = Alignment.Center,
      ) { Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, tint = Palette.accentInk, modifier = Modifier.size(20.dp)) }
    }
  }

  if (camera) CameraScreen(onClose = { camera = false }, chatSend = { shot -> sendPhoto(shot) })
  if (reporting) {
    ReportReasonsSheet("Raporlar ekibimize gider ve sohbet incelenir.", onDismiss = { reporting = false }) { reason ->
      app.scope.launch {
        try {
          Api.reportUser(otherId, reason, messages.lastOrNull { !it.mine }?.id)
          app.show("Rapor alındı. Teşekkürler, inceleyeceğiz.")
        } catch (e: Throwable) { app.show(AppError.from(e).description) }
      }
      reporting = false
    }
  }
}

private fun intro(i: ChatInfo): String = when {
  i.isMatch -> "Karşılıklı beğendiniz. Her mesajda süre 24 saate döner; yazıştıkça sohbet kapanmaz."
  i.incomingRequest -> "${i.displayName} sana eşleşmeden yazdı. Yanıtlarsan sohbet açılır."
  else -> "Henüz eşleşmediniz. Yanıt gelene kadar tek mesaj hakkın var; fotoğraf gönderemezsin."
}

@Composable
private fun Note(s: String, modifier: Modifier = Modifier) {
  Text(s, style = Typo.body(13f), color = Palette.muted, textAlign = TextAlign.Center, modifier = modifier.fillMaxWidth().padding(horizontal = 24.dp))
}

@Composable
private fun Bubble(m: ChatMessage) {
  Row(Modifier.fillMaxWidth().alpha(if (m.pending) 0.6f else 1f)) {
    if (m.mine) Spacer(Modifier.weight(1f).widthIn(min = 60.dp))
    val path = m.mediaPath
    if (path != null) {
      RemoteImage(path, Modifier.width(200.dp).height(266.dp).clip(RoundedCornerShape(18.dp)).semantics { contentDescription = "Anlık fotoğraf" })
    } else {
      Text(
        m.body ?: "", style = Typo.body(16f), color = if (m.mine) Palette.accentInk else Palette.paper,
        modifier = Modifier.widthIn(max = 280.dp).clip(RoundedCornerShape(20.dp)).background(if (m.mine) Palette.accent else Palette.raised)
          .padding(horizontal = 14.dp, vertical = 10.dp),
      )
    }
    if (!m.mine) Spacer(Modifier.weight(1f).widthIn(min = 60.dp))
  }
}
