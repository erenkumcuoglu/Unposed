package com.omegadijital.unposed.features.profile

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.omegadijital.unposed.BuildConfig
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.PaywallContext
import com.omegadijital.unposed.core.ActivePhoto
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.Profile
import com.omegadijital.unposed.design.Countdown
import com.omegadijital.unposed.design.CreditChip
import com.omegadijital.unposed.design.EmptyCard
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillContainer
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.SectionHeader
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.rememberNow
import com.omegadijital.unposed.features.credits.BlockedSheet
import com.omegadijital.unposed.features.credits.DeleteAccountSheet
import com.omegadijital.unposed.features.credits.InviteSheet
import com.omegadijital.unposed.features.feed.RemoteImage
import kotlinx.coroutines.launch

/**
 * Profil ve ayarlar (#16): aktif kare ve kalan süre, öne çıkarma ve süre uzatma, davet, kredi,
 * bildirimler, engellenenler, kurallar, çıkış ve hesap silme.
 */
@Composable
fun ProfileScreen() {
  val app = LocalApp.current
  val context = LocalContext.current
  val scope = rememberCoroutineScope()
  var confirmSignOut by remember { mutableStateOf(false) }
  var invite by remember { mutableStateOf(false) }
  var blocked by remember { mutableStateOf(false) }
  var deleting by remember { mutableStateOf(false) }
  var busy by remember { mutableStateOf(false) }
  var captioning by remember { mutableStateOf(false) }
  var confirmPhotoDelete by remember { mutableStateOf(false) }
  var notificationsOn by remember { mutableStateOf(NotificationManagerCompat.from(context).areNotificationsEnabled()) }
  var notificationsAsked by remember { mutableStateOf(context.getSharedPreferences("unposed", 0).getBoolean("notifications.asked", false)) }
  val cfg = app.config
  val p = app.profile

  val lifecycle = LocalLifecycleOwner.current
  DisposableEffect(lifecycle) {
    val obs = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_RESUME) notificationsOn = NotificationManagerCompat.from(context).areNotificationsEnabled() }
    lifecycle.lifecycle.addObserver(obs)
    onDispose { lifecycle.lifecycle.removeObserver(obs) }
  }
  val notifLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
    notificationsOn = granted
    notificationsAsked = true
    context.getSharedPreferences("unposed", 0).edit().putBoolean("notifications.asked", true).apply()
  }
  fun open(url: String) = context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))

  Column(Modifier.fillMaxSize()) {
    SectionHeader("Profil") { CreditChip(app.state?.balance ?: 0, "kredi") { app.paywall = PaywallContext.General } }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
      val photo = app.activePhoto
      if (photo != null && p != null) {
        Card(photo, p)
        Row(Modifier.padding(horizontal = 18.dp).padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
          CostButton("Öne çıkar", cfg.cost("cost_boost"), !busy, Modifier.weight(1f)) {
            busy = true
            scope.launch {
              val m = cfg.cost("boost_minutes")
              if (app.spend(PaywallContext.Boost) { Api.boost() }) {
                app.show(if (m == 60) "Karen bir saat boyunca akışın tepesinde." else "Karen $m dakika boyunca akışın tepesinde.")
              }
              busy = false
            }
          }
          CostButton("Süreyi uzat", cfg.cost("cost_life"), !busy, Modifier.weight(1f)) {
            busy = true
            scope.launch {
              if (app.spend(PaywallContext.Life) { Api.extendPhoto() }) app.show("Karenin ömrüne ${cfg.cost("life_extend_hours")} saat eklendi.")
              busy = false
            }
          }
        }
        Group {
          if (photo.captionLocked != true) {
            ListRow("Duygu ve not ekle", chevron = true) { captioning = true }
            RowDivider()
          }
          ListRow("Kareyi sil", tint = Palette.danger) { confirmPhotoDelete = true }
        }
      } else if (p != null) {
        EmptyCard(
          "${p.displayName}, ${p.age} · ${p.homeCity?.name ?: ""}", "Şu an yayında karen yok. Profil fotoğrafın, çektiğin son karedir.",
          Modifier.padding(horizontal = 18.dp),
        ) { PillButton("Kare çek", kind = PillKind.Accent, height = 46.dp) { app.cameraOpen = true } }
      }
      Group {
        ListRow("Arkadaşını davet et", "ikinize de ${cfg.cost("referral_reward")} kredi") { invite = true }
        RowDivider()
        ListRow("Kredi al", "${app.state?.balance ?: 0} kredi") { app.paywall = PaywallContext.General }
      }
      Group {
        if (com.omegadijital.unposed.core.Links.PUSH_NOTIFICATIONS) {
          ListRow("Bildirimler", if (notificationsOn) "Açık" else if (notificationsAsked) "Kapalı" else "Aç") {
            if (!notificationsOn && Build.VERSION.SDK_INT >= 33 && !notificationsAsked) notifLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            else context.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName))
          }
          RowDivider()
        }
        if (app.lock.available) {
          ListRow("Uygulama kilidi", if (app.lock.enabled) "Açık" else "Kapalı") { scope.launch { app.lock.setEnabled(!app.lock.enabled) } }
          RowDivider()
        }
        ListRow("Engellenenler", chevron = true) { blocked = true }
        RowDivider()
        ListRow("Topluluk kuralları", chevron = true) { open(com.omegadijital.unposed.core.Links.COMMUNITY) }
        RowDivider()
        ListRow("Kullanım şartları", chevron = true) { open(com.omegadijital.unposed.core.Links.TERMS) }
        RowDivider()
        ListRow("Gizlilik politikası", chevron = true) { open(com.omegadijital.unposed.core.Links.PRIVACY) }
        RowDivider()
        ListRow("KVKK aydınlatma metni", chevron = true) { open(com.omegadijital.unposed.core.Links.KVKK) }
        // Destek satırı yalnızca adres doluyken (iOS ile aynı).
        if (com.omegadijital.unposed.core.Links.SUPPORT_EMAIL.isNotEmpty()) {
          RowDivider()
          ListRow("Destek", com.omegadijital.unposed.core.Links.SUPPORT_EMAIL, chevron = true) {
            val mail = com.omegadijital.unposed.core.Links.SUPPORT_EMAIL
            runCatching { context.startActivity(Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:$mail")).putExtra(Intent.EXTRA_SUBJECT, "Unposed destek")) }
              .onFailure { app.show(mail) }
          }
        }
      }
      Group {
        ListRow("Çıkış yap") { confirmSignOut = true }
        RowDivider()
        ListRow("Hesabı sil", tint = Palette.danger) { deleting = true }
      }
      if (BuildConfig.DEBUG) Text("Hata ayıklama derlemesi · yerel sunucu", style = Typo.body(12f), color = Palette.muted, modifier = Modifier.padding(top = 14.dp))
      Spacer(Modifier.height(120.dp))
    }
  }

  if (confirmSignOut) {
    AlertDialog(
      onDismissRequest = { confirmSignOut = false },
      containerColor = Palette.surface,
      title = { Text("Çıkış yapılsın mı?", style = Typo.display(22f), color = Palette.paper) },
      confirmButton = { TextButton({ confirmSignOut = false; scope.launch { app.signOut() } }) { Text("Çıkış yap", color = Palette.danger, style = Typo.body(15f, FontWeight.SemiBold)) } },
      dismissButton = { TextButton({ confirmSignOut = false }) { Text("Vazgeç", color = Palette.paper, style = Typo.body(15f)) } },
    )
  }
  if (invite) InviteSheet { invite = false }
  if (captioning) com.omegadijital.unposed.features.camera.CaptionSheet { captioning = false }
  if (confirmPhotoDelete) com.omegadijital.unposed.features.camera.DeletePhotoDialog({ confirmPhotoDelete = false })
  if (blocked) BlockedSheet { blocked = false }
  if (deleting) DeleteAccountSheet { deleting = false }
}

@Composable
private fun Card(photo: ActivePhoto, p: Profile) {
  val now = rememberNow()
  Box(Modifier.padding(horizontal = 18.dp).fillMaxWidth().aspectRatio(4f / 5f).clip(RoundedCornerShape(24.dp))) {
    RemoteImage(photo.path, Modifier.fillMaxSize(), placeholder = photo.thumbPath)
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.55f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.8f))))
    Column(Modifier.align(Alignment.BottomStart).padding(start = 18.dp, end = 18.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
      photo.note?.let { Text("“$it”", style = Typo.body(15f, FontWeight.Medium), color = Palette.paper, modifier = Modifier.padding(bottom = 6.dp)) }
      Text("${p.displayName}, ${p.age}", style = Typo.display(30f), color = Palette.paper)
      Countdown(photo.expiresAt, Typo.body(14f), Palette.paper.copy(alpha = 0.85f), prefix = "${p.homeCity?.name ?: ""} · ", suffix = " kaldı")
    }
    com.omegadijital.unposed.core.Mood.of(photo.mood)?.let {
      com.omegadijital.unposed.features.camera.MoodSticker(it, Modifier.align(Alignment.TopEnd).padding(14.dp))
    }
    val until = photo.boostedUntil
    if (until != null && until > now) {
      Countdown(
        until, Typo.body(12f, FontWeight.SemiBold), Palette.accentInk, prefix = "Öne çıkarıldı · ",
        modifier = Modifier.padding(14.dp).clip(CircleShape).background(Palette.accent).padding(horizontal = 9.dp, vertical = 4.dp),
      )
    }
  }
}

@Composable
private fun CostButton(title: String, cost: Int, enabled: Boolean, modifier: Modifier, onClick: () -> Unit) {
  PillContainer(modifier, PillKind.Ghost, 50.dp, enabled, onClick) {
    Text(title, style = Typo.body(16f, FontWeight.SemiBold), color = Palette.paper)
    Spacer(Modifier.size(6.dp))
    Text("$cost kredi", style = Typo.body(13f), color = Palette.muted)
  }
}

@Composable
private fun Group(content: @Composable ColumnScope.() -> Unit) {
  Column(
    Modifier.padding(horizontal = 18.dp).padding(top = 10.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Palette.surface),
    content = content,
  )
}

@Composable
private fun RowDivider() { Box(Modifier.padding(start = 16.dp).fillMaxWidth().height(1.dp).background(Palette.line)) }

@Composable
private fun ListRow(title: String, detail: String? = null, chevron: Boolean = false, tint: Color = Palette.paper, onClick: () -> Unit) {
  Row(
    Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(onClick = onClick).padding(horizontal = 16.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Text(title, style = Typo.body(16f), color = tint, modifier = Modifier.weight(1f))
    if (detail != null) Text(detail, style = Typo.body(15f), color = Palette.muted)
    if (chevron) Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null, tint = Palette.muted, modifier = Modifier.size(20.dp))
  }
}
