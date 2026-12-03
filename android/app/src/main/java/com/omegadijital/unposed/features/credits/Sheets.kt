package com.omegadijital.unposed.features.credits

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.PaywallContext
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.BlockedUser
import com.omegadijital.unposed.core.City
import com.omegadijital.unposed.core.ReportReason
import com.omegadijital.unposed.design.Countdown
import com.omegadijital.unposed.design.Divider
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Segmented
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.UnposedTextField
import com.omegadijital.unposed.design.rememberNow
import kotlinx.coroutines.launch
import java.text.Collator
import java.util.Locale
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll

private val tr = Locale("tr", "TR")

/** Alttan açılan pencerelerin ortak görünümü (prototip .sheet). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun UnposedSheet(onDismiss: () -> Unit, skipPartial: Boolean = true, content: @Composable ColumnScope.() -> Unit) {
  ModalBottomSheet(
    onDismissRequest = onDismiss,
    sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = skipPartial),
    containerColor = Palette.surface,
    shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
    dragHandle = {
      androidx.compose.foundation.layout.Box(
        Modifier.padding(top = 10.dp).height(5.dp).fillMaxWidth(0.1f).clip(RoundedCornerShape(3.dp)).background(Palette.line)
      )
    },
  ) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 18.dp, bottom = 16.dp).navigationBarsPadding(), content = content)
  }
}

@Composable
fun SheetTitle(title: String, message: String?) {
  Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Text(title, style = Typo.display(28f), color = Palette.paper)
    if (message != null) Text(message, style = Typo.body(15f), color = Palette.muted)
  }
}

/** Raporlama nedenleri (kare ve sohbet için ortak). */
@Composable
fun ReportSheetContent(subtitle: String, pick: (ReportReason) -> Unit) {
  Text("Neden raporluyorsun?", style = Typo.display(28f), color = Palette.paper)
  Text(subtitle, style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(top = 8.dp, bottom = 12.dp))
  ReportReason.entries.forEach { r ->
    Column {
      Text(
        r.label, style = Typo.body(16f), color = Palette.paper,
        modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).clickable { pick(r) }.padding(vertical = 14.dp),
      )
      Divider()
    }
  }
}

// Akış filtresi (#20): Herkes / Kadınlar / Erkekler, filter_hours boyunca açık

private val filterOptions = listOf("all", "k", "e")
private fun filterLabel(g: String) = mapOf("all" to "Herkes", "k" to "Kadınlar", "e" to "Erkekler")[g] ?: g

@Composable
fun FilterSheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  val now = rememberNow()
  val active = app.state?.filter?.takeIf { it.until > now }
  var pick by remember { mutableStateOf(active?.gender ?: "all") }
  var busy by remember { mutableStateOf(false) }
  val cfg = app.config
  UnposedSheet(onDismiss) {
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
      Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("Akışta kimler olsun?", style = Typo.display(28f), color = Palette.paper)
        if (active != null) Countdown(active.until, Typo.body(15f), Palette.muted, prefix = "Filtren açık: ")
        else Text("Filtre ${cfg.cost("filter_hours")} saat açık kalır.", style = Typo.body(15f), color = Palette.muted)
      }
      Segmented(filterOptions, pick, ::filterLabel) { pick = it }
      val title = if (active != null || pick == "all") "Uygula" else "${cfg.cost("filter_hours")} saat aç · ${cfg.cost("cost_filter")} kredi"
      PillButton(title, Modifier.fillMaxWidth(), PillKind.Accent, busy = busy) {
        busy = true
        scope.launch {
          val p = pick
          if (app.spend(PaywallContext.Filter) { Api.setFilter(p) }) {
            onDismiss()
            app.show(if (p == "all") "Akışta herkes görünüyor." else "Akışta yalnızca ${filterLabel(p).lowercase(tr)} görünüyor.")
          } else if (app.paywall != null) onDismiss()
          busy = false
        }
      }
    }
  }
}

// Akış şehri (#20): kendi şehrine dönmek ücretsiz, başka şehre günde bir ücretsiz

@Composable
fun CitySheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var cities by remember { mutableStateOf<List<City>>(emptyList()) }
  var query by remember { mutableStateOf("") }
  var busy by remember { mutableStateOf(false) }
  val home = app.profile?.homeCity
  val current = app.profile?.feedCity ?: home
  LaunchedEffect(Unit) { runCatching { Api.cities() }.getOrNull()?.let { cities = it } }
  val collator = remember { Collator.getInstance(tr) }
  fun rank(c: City) = if (c == current) 0 else if (c == home) 1 else 2
  val q = query.trim().lowercase(tr)
  val shown = (if (q.isEmpty()) cities else cities.filter { it.name.lowercase(tr).contains(q) })
    .sortedWith(compareBy<City> { rank(it) }.thenComparator { a, b -> collator.compare(a.name, b.name) })

  UnposedSheet(onDismiss) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
      val free = app.state?.freeCityChangeLeft ?: true
      SheetTitle(
        "Hangi şehrin akışı?",
        (if (free) "Bugünkü ücretsiz değişikliğin duruyor." else "Bugünkü ücretsiz değişikliğini kullandın; yenisi ${app.config.cost("cost_city_change")} kredi.") +
          " Kendi şehrine dönmek ücretsiz.",
      )
      UnposedTextField(query, { query = it }, "Şehir ara")
      LazyColumn(Modifier.fillMaxWidth().heightIn(max = 420.dp)) {
        items(shown, key = { it.id }) { c ->
          Column {
            Row(
              Modifier.fillMaxWidth().heightIn(min = 50.dp).clickable(enabled = !busy) {
                if (c == current) { onDismiss(); return@clickable }
                busy = true
                scope.launch {
                  if (app.spend(PaywallContext.City) { Api.setFeedCity(c.id) }) { onDismiss(); app.show("Akışın artık ${c.name}.") }
                  else if (app.paywall != null) onDismiss()
                  busy = false
                }
              },
              verticalAlignment = Alignment.CenterVertically,
            ) {
              Text(c.name, style = Typo.body(16f, if (c == current) FontWeight.SemiBold else FontWeight.Normal), color = Palette.paper, modifier = Modifier.weight(1f))
              Text(
                if (c == current) "şu an buradasın" else if (c == home) "konumun" else "",
                style = Typo.body(13f), color = if (c == current) Palette.accent else Palette.muted,
              )
            }
            Divider()
          }
        }
      }
    }
  }
}

// Davet programı (#22, göç 20261203120000_referral_program.sql). Metinler iOS InviteSheet / InvitePromoCard ile aynı.

@Composable
fun InviteSheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val context = LocalContext.current
  var copied by remember { mutableStateOf(false) }
  var data by remember { mutableStateOf<com.omegadijital.unposed.core.Referrals?>(null) }
  LaunchedEffect(Unit) { data = runCatching { Api.myReferrals() }.getOrNull() }
  val url = app.profile?.let { com.omegadijital.unposed.core.Links.invite(it.inviteCode) }
  val cfg = app.config
  val referrer = data?.rules?.referrer ?: cfg.int("referral_reward_referrer") ?: 15
  val referee = data?.rules?.referee ?: cfg.int("referral_reward_referee") ?: 10
  val bonus = data?.rules?.purchaseBonus ?: cfg.int("referral_purchase_bonus") ?: 5
  val days = data?.rules?.purchaseDays ?: cfg.int("referral_purchase_days") ?: 90
  UnposedSheet(onDismiss) {
    Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(18.dp)) {
      SheetTitle(
        "Arkadaşını getir, kredi kazan.",
        "Arkadaşın bağlantınla katılıp ilk karesini paylaşınca sen $referrer, o $referee kredi kazanır. " +
          "İlk $days gününde yaptığı her satın almada sana $bonus kredi daha.",
      )
      data?.takeIf { it.invited > 0 }?.let { d ->
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
          InviteStat("${d.joined}", "katıldı", Modifier.weight(1f))
          InviteStat("${d.earned}", "kazandın", Modifier.weight(1f))
          if (d.pending > 0) InviteStat("+${d.pending}", "yolda", Modifier.weight(1f))
        }
      }
      if (url != null) {
        val shape = RoundedCornerShape(14.dp)
        Row(
          Modifier.fillMaxWidth().height(52.dp).clip(shape).background(Palette.ink).border(1.dp, Palette.line, shape).padding(horizontal = 16.dp),
          verticalAlignment = Alignment.CenterVertically,
        ) {
          Text(url.removePrefix("https://"), style = Typo.body(15f), color = Palette.paper, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
          Text(
            if (copied) "Kopyalandı" else "Kopyala", style = Typo.body(15f, FontWeight.SemiBold), color = Palette.accent,
            modifier = Modifier.clickable {
              (context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("Unposed", url))
              copied = true
            }.padding(8.dp),
          )
        }
        PillButton("Bağlantıyı paylaş", Modifier.fillMaxWidth(), PillKind.Accent) {
          com.omegadijital.unposed.core.Analytics.track("share_tapped", mapOf("content_type" to "invite"))
          val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, "Unposed'a bağlantımla katıl; ilk kareni paylaşınca $referee kredi senin. $url")
          }
          context.startActivity(Intent.createChooser(send, null))
        }
      }
      data?.people?.takeIf { it.isNotEmpty() }?.let { people ->
        val now = System.currentTimeMillis()
        val fmt = remember { java.text.SimpleDateFormat("d MMMM", Locale("tr", "TR")) }
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Palette.ink)) {
          people.forEachIndexed { i, p ->
            if (i > 0) Divider()
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
              Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(p.name ?: "Bir kullanıcı", style = Typo.body(16f), color = if (p.name == null) Palette.muted else Palette.paper)
                Text(
                  when {
                    p.hidden -> if (p.joined) "Katıldı" else "Bekliyor"
                    !p.joined -> "İlk karesini bekliyor"
                    p.bonusUntil != null && p.bonusUntil > now -> "Satın almaları ${fmt.format(java.util.Date(p.bonusUntil))} tarihine kadar kazandırır"
                    else -> "Katıldı"
                  },
                  style = Typo.body(13f), color = Palette.muted,
                )
              }
            }
          }
        }
      }
      Text(
        "Krediler davet ettiğin kişinin ilk karesinden sonra hesabına geçer. Satın alma kredisi, iade süresi için ${data?.rules?.delayHours ?: 48} saat sonra yazılır.",
        style = Typo.body(12.5f), color = Palette.muted,
      )
    }
  }
}

@Composable
private fun InviteStat(value: String, label: String, modifier: Modifier) {
  Column(modifier.clip(RoundedCornerShape(14.dp)).background(Palette.ink).padding(14.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
    Text(value, style = Typo.display(26f), color = Palette.paper)
    Text(label, style = Typo.body(13f), color = Palette.muted)
  }
}

/** Profil'deki davet tanıtım kartı: kural tek cümlede, kazanç varsa altında. */
@Composable
fun InvitePromoCard(modifier: Modifier = Modifier, open: () -> Unit) {
  val app = LocalApp.current
  val cfg = app.config
  var earned by remember { mutableStateOf(0) }
  LaunchedEffect(app.revision) { runCatching { Api.myReferrals() }.getOrNull()?.let { earned = it.earned } }
  Column(
    modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Palette.surface).padding(18.dp),
    verticalArrangement = Arrangement.spacedBy(6.dp),
  ) {
    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Text("+${cfg.int("referral_reward_referrer") ?: 15}", style = Typo.display(34f), color = Palette.accent)
      Text("kredi her arkadaşın için", style = Typo.body(15f, FontWeight.SemiBold), color = Palette.paper, modifier = Modifier.padding(bottom = 6.dp))
    }
    Text(
      "Arkadaşın ${cfg.int("referral_reward_referee") ?: 10} kredi alır. Onun her satın almasında sana ${cfg.int("referral_purchase_bonus") ?: 5} kredi daha.",
      style = Typo.body(14f), color = Palette.muted,
    )
    if (earned > 0) Text("Şimdiye kadar davetlerden $earned kredi kazandın.", style = Typo.body(13f), color = Palette.paper)
    PillButton("Arkadaşını davet et", Modifier.fillMaxWidth().padding(top = 8.dp), PillKind.Accent, height = 46.dp) { open() }
  }
}

// Engellenenler (#16)

@Composable
fun BlockedSheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var list by remember { mutableStateOf<List<BlockedUser>?>(null) }
  LaunchedEffect(Unit) { list = runCatching { Api.blocks() }.getOrNull() }
  UnposedSheet(onDismiss) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
      SheetTitle("Engellenenler", "Engellediğin kişiler seni ve kareni görmez, sana yazamaz.")
      if (list?.isEmpty() == true) Text("Kimseyi engellemedin.", style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(top = 8.dp, bottom = 40.dp))
      LazyColumn(Modifier.heightIn(max = 420.dp)) {
        items(list.orEmpty(), key = { it.userId }) { u ->
          Column {
            Row(Modifier.fillMaxWidth().heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) {
              Text(u.displayName, style = Typo.body(16f), color = Palette.paper, modifier = Modifier.weight(1f))
              Text(
                "Engeli kaldır", style = Typo.body(14f, FontWeight.SemiBold), color = Palette.accent,
                modifier = Modifier.clickable {
                  scope.launch {
                    try {
                      Api.unblock(u.userId)
                      list = list?.filter { it.userId != u.userId }
                      app.revision += 1
                      app.show("${u.displayName} için engel kaldırıldı.")
                    } catch (e: Throwable) { app.show(AppError.from(e).description) }
                  }
                }.padding(8.dp),
              )
            }
            Divider()
          }
        }
      }
    }
  }
}

// Hesap silme (#16)

@Composable
fun DeleteAccountSheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var busy by remember { mutableStateOf(false) }
  UnposedSheet(onDismiss) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
      SheetTitle(
        "Hesabını silmek üzeresin.",
        com.omegadijital.unposed.core.LegalCopy.deleteAccount(app.state?.balance ?: 0),
      )
      Text(com.omegadijital.unposed.core.LegalCopy.DELETE_ACCOUNT_RETENTION, style = Typo.body(13f), color = Palette.muted)
      PillButton("Hesabımı kalıcı olarak sil", Modifier.fillMaxWidth().padding(top = 6.dp), PillKind.Danger, busy = busy) {
        busy = true
        scope.launch {
          try { Api.deleteAccount(); onDismiss(); app.signOut() } catch (e: Throwable) { app.show(AppError.from(e).description) }
          busy = false
        }
      }
      PillButton("Vazgeç", Modifier.fillMaxWidth(), PillKind.Ghost, enabled = !busy) { onDismiss() }
    }
  }
}

// Bildirimler (k18): izin durumu ve üç tercih (iOS NotificationsSheet ile aynı metinler).

@Composable
fun NotificationsSheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val context = LocalContext.current
  val scope = rememberCoroutineScope()
  val prefsStore = remember { context.getSharedPreferences("unposed", 0) }
  var allowed by remember { mutableStateOf(com.omegadijital.unposed.core.Push.permitted(context)) }
  var asked by remember { mutableStateOf(prefsStore.getBoolean("notifications.asked", false)) }
  var prefs by remember { mutableStateOf<com.omegadijital.unposed.core.PushPrefs?>(null) }
  LaunchedEffect(Unit) { prefs = runCatching { Api.pushPrefs() }.getOrNull() }
  val launcher = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { granted ->
    asked = true; allowed = granted
    prefsStore.edit().putBoolean("notifications.asked", true).apply()
    if (granted) com.omegadijital.unposed.core.Push.register(context)
  }
  fun toggle(change: (com.omegadijital.unposed.core.PushPrefs) -> com.omegadijital.unposed.core.PushPrefs) {
    val p = prefs?.let(change) ?: return
    prefs = p
    scope.launch {
      try { prefs = Api.setPushPrefs(p) } catch (e: Throwable) { app.show(AppError.from(e).description) }
    }
  }
  UnposedSheet(onDismiss) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
      SheetTitle(
        "Bildirimler",
        if (allowed) "Bildirimde kimin yazdığı ya da ne yazdığı görünmez; uygulamayı açınca görürsün."
        else "Yeni mesaj, beğeni ve eşleşmeden haberin olsun. Bildirimde isim ve içerik görünmez.",
      )
      when {
        allowed -> Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Palette.ink)) {
          PrefRow("Yeni mesaj", prefs?.messages) { toggle { it.copy(messages = !it.messages) } }
          Divider()
          PrefRow("Beğeni", prefs?.likes) { toggle { it.copy(likes = !it.likes) } }
          Divider()
          PrefRow("Eşleşme", prefs?.matches) { toggle { it.copy(matches = !it.matches) } }
        }
        // İzin kalıcı reddedildiyse sistem penceresi çıkmaz: uygulamanın bildirim ayarları açılır.
        asked || android.os.Build.VERSION.SDK_INT < 33 -> PillButton("Ayarlar'dan bildirimleri aç", Modifier.fillMaxWidth(), PillKind.Accent) {
          context.startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName))
          onDismiss()
        }
        else -> PillButton("Bildirimleri aç", Modifier.fillMaxWidth(), PillKind.Accent) { launcher.launch(android.Manifest.permission.POST_NOTIFICATIONS) }
      }
    }
  }
}

@Composable
private fun PrefRow(title: String, on: Boolean?, onClick: () -> Unit) {
  Row(
    Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = on != null, onClick = onClick).padding(horizontal = 16.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Text(title, style = Typo.body(16f), color = Palette.paper, modifier = Modifier.weight(1f))
    Text(on?.let { if (it) "Açık" else "Kapalı" } ?: "", style = Typo.body(15f), color = Palette.muted)
  }
}
