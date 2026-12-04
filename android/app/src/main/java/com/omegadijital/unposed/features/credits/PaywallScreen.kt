package com.omegadijital.unposed.features.credits

import androidx.compose.ui.text.withStyle
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.FilterList
import androidx.compose.material.icons.outlined.Place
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.AppModel
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.PaywallContext
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.CreditPack
import com.omegadijital.unposed.design.Motion
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.RoundIconButton
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.monospacedDigits
import com.omegadijital.unposed.features.feed.RemoteImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Ödeme duvarı (prototip #pay): fayda anlatımı, paketler, satın al. Bedeller ve paketler app_config'ten. */
@Composable
fun PaywallScreen(context: PaywallContext) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  val slides = PaywallContext.slides
  var page by remember { mutableIntStateOf(slides.indexOf(context).coerceAtLeast(0)) }
  var autoplay by remember { mutableStateOf(context == PaywallContext.General) }
  var selected by remember { mutableStateOf<String?>(null) }
  var busy by remember { mutableStateOf(false) }
  val cfg = app.config
  val packs = cfg.packs
  // Deneme satın alması yalnızca hata ayıklama derlemesinde ve sunucu izin verirse (yayın derlemesi hiç çağırmaz).
  val devMode = com.omegadijital.unposed.BuildConfig.DEBUG && cfg.devPurchases
  val activity = androidx.compose.ui.platform.LocalContext.current as android.app.Activity
  var storePrices by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
  LaunchedEffect(packs.map { it.productId }) { storePrices = com.omegadijital.unposed.core.Store.prices(packs.map { it.productId }) }
  val pack: CreditPack? = packs.firstOrNull { it.productId == selected } ?: packs.firstOrNull { it.featured } ?: packs.firstOrNull()

  val placement = context.name.lowercase()
  LaunchedEffect(Unit) { com.omegadijital.unposed.core.Analytics.track("paywall_viewed", mapOf("placement" to placement, "variant" to "a")) }
  fun close() { app.paywall = null }
  fun next() { page = (page + 1) % slides.size }
  BackHandler { close() }
  LaunchedEffect(autoplay) { while (autoplay) { delay(3200); if (autoplay) next() } }

  Column(Modifier.fillMaxSize().background(Palette.ink).safeDrawingPadding()) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp).padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
      Row(
        Modifier.height(36.dp).clip(CircleShape).background(Palette.surface).border(1.dp, Palette.line, CircleShape).padding(horizontal = 13.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
      ) {
        Icon(Icons.Outlined.AddCircleOutline, null, tint = Palette.accent, modifier = Modifier.size(17.dp))
        Text("${app.state?.balance ?: 0} kredin var", style = Typo.body(13.5f, FontWeight.Medium).monospacedDigits(), color = Palette.accent)
      }
      Spacer(Modifier.weight(1f))
      RoundIconButton(Icons.Outlined.Close, "Kapat") { close() }
    }

    AnimatedContent(
      page, transitionSpec = { (slideInHorizontally(Motion.ease()) { it / 2 } + fadeIn(Motion.ease())) togetherWith fadeOut(tween(200)) },
      modifier = Modifier.padding(top = 12.dp).fillMaxWidth().height(260.dp).clickable(indication = null, interactionSource = null) { autoplay = false; next() },
      label = "ill",
    ) { p -> Illustration(slides[p], app) }

    val (title, body) = copy(slides[page], app)
    Column(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
      Text(title, style = Typo.display(40f), color = Palette.paper)
      Text(body, style = Typo.body(16f), color = Palette.muted)
      Row(Modifier.padding(top = 6.dp).clearAndSetSemantics { }, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        slides.indices.forEach { i ->
          val w by animateDpAsState(if (i == page) 18.dp else 6.dp, Motion.ease(), label = "dot")
          Box(Modifier.width(w).height(6.dp).clip(CircleShape).background(if (i == page) Palette.paper else Palette.line))
        }
      }
    }

    Spacer(Modifier.weight(1f).heightIn(min = 12.dp))

    Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      packs.forEach { p ->
        val on = p.productId == pack?.productId
        val shape = RoundedCornerShape(18.dp)
        Column(
          Modifier.weight(1f).clip(shape).background(Palette.surface)
            .border(if (on) 2.dp else 1.dp, if (on) Palette.accent else Palette.line, shape)
            .clickable { selected = p.productId }.semantics { this.selected = on }.padding(vertical = 14.dp),
          horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
          Text("${p.credits}", style = Typo.display(30f).monospacedDigits(), color = Palette.paper)
          Text("kredi", style = Typo.body(12.5f), color = Palette.muted)
          Text(storePrices[p.productId] ?: (if (devMode) p.examplePrice else null) ?: "—", style = Typo.body(14f, FontWeight.SemiBold), color = Palette.paper, modifier = Modifier.padding(top = 6.dp))
        }
      }
    }

    PillButton(
      pack?.let { "${it.credits} kredi al" } ?: "Paket yok",
      Modifier.fillMaxWidth().padding(horizontal = 18.dp).padding(top = 12.dp), PillKind.Accent,
      enabled = pack != null, busy = busy,
    ) {
      val p = pack ?: return@PillButton
      com.omegadijital.unposed.core.Analytics.track("purchase_started", mapOf("product_id" to p.productId, "placement" to placement))
      if (devMode) {
        busy = true
        scope.launch {
          try {
            val r = Api.devPurchase(p.productId)
            app.apply(r.state)
            // Yerel deneme: ödeme alınmaz, fiyat 0 (yalnız env "dev").
            com.omegadijital.unposed.core.Analytics.track("purchase_completed", mapOf("product_id" to p.productId, "price" to 0.0, "currency" to "TRY", "is_trial" to false))
            app.paywall = null
            app.celebration = r.credits
          } catch (e: Throwable) { app.show(AppError.from(e).description) }
          busy = false
        }
        return@PillButton
      }
      if (!com.omegadijital.unposed.core.Store.configured) {
        app.show(com.omegadijital.unposed.core.Store.UNAVAILABLE)
        return@PillButton
      }
      busy = true
      scope.launch {
        val before = app.state?.balance ?: 0
        when (val r = com.omegadijital.unposed.core.Store.purchase(activity, p.productId)) {
          com.omegadijital.unposed.core.Store.Outcome.Purchased -> {
            val price = com.omegadijital.unposed.core.Store.priceInfo(p.productId)
            com.omegadijital.unposed.core.Analytics.track(
              "purchase_completed",
              mapOf("product_id" to p.productId, "price" to price?.first, "currency" to price?.second, "is_trial" to false),
            )
            com.omegadijital.unposed.core.AdMeasurement.purchased(price?.first, price?.second)
            // Krediyi sunucu yazar (RevenueCat webhook); bakiye artana kadar kısa aralıklarla tazelenir.
            var added = 0
            repeat(10) {
              if (added > 0) return@repeat
              delay(1500)
              app.refreshQuietly()
              added = (app.state?.balance ?: 0) - before
            }
            app.paywall = null
            if (added > 0) app.celebration = added
            else app.show("Satın alma alındı. Krediler birkaç saniye içinde hesabına geçecek.")
          }
          com.omegadijital.unposed.core.Store.Outcome.Cancelled -> {}
          is com.omegadijital.unposed.core.Store.Outcome.Failed -> app.show(r.message)
        }
        busy = false
      }
    }
    // Davet programı: ödeme yerine arkadaş getirme yolu (iOS ile aynı satır).
    Text(
      androidx.compose.ui.text.buildAnnotatedString {
        append("Ya da arkadaşını getir: ")
        withStyle(androidx.compose.ui.text.SpanStyle(color = Palette.accent)) { append("+${cfg.int("referral_reward_referrer") ?: 15} kredi") }
      },
      style = Typo.body(14f, FontWeight.SemiBold), color = Palette.paper,
      modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 6.dp).heightIn(min = 40.dp)
        .clickable { app.paywall = null; app.inviteOpen = true }.padding(horizontal = 12.dp, vertical = 10.dp),
    )
    // Ön bilgilendirme (mesafeli satış): metin app_config.purchase_notice'ten, kesin hali avukattan gelecek (iOS ile aynı satır).
    val notice = cfg.string("purchase_notice") ?: com.omegadijital.unposed.core.LegalCopy.PURCHASE_NOTICE_FALLBACK
    Text(
      androidx.compose.ui.text.buildAnnotatedString {
        append("Tek seferlik. Kredilerin süresi dolmaz.")
        if (devMode) append(" Yerel deneme: fiyatlar örnek, ödeme alınmaz.")
        append(" $notice ")
        withLink(
          androidx.compose.ui.text.LinkAnnotation.Url(
            com.omegadijital.unposed.core.Links.TERMS,
            androidx.compose.ui.text.TextLinkStyles(androidx.compose.ui.text.SpanStyle(color = Palette.paper, textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline)),
          )
        ) { append("Kullanım Şartları") }
      },
      style = Typo.body(12.5f), color = Palette.muted, textAlign = TextAlign.Center,
      modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(top = 10.dp, bottom = 8.dp),
    )
  }
}

private fun copy(c: PaywallContext, app: AppModel): Pair<String, String> {
  val cfg = app.config
  val m = cfg.cost("boost_minutes")
  return when (c) {
    PaywallContext.Message -> "Sohbet yarıda\nkalmasın." to "Günlük ${cfg.cost("free_messages_per_day")} mesajdan sonra ${cfg.cost("cost_message")} kredi, 1 mesaj."
    PaywallContext.Boost -> (if (m == 60) "Bir saat\nen tepede." else "$m dakika\nen tepede.") to "Karen akışın ilk sırasına çıkar."
    PaywallContext.Life -> "Güzel kare\nbiraz daha kalsın." to "Karenin ömrüne ${cfg.cost("life_extend_hours")} saat ekle."
    PaywallContext.Filter -> "Akışı\nsen seç." to "Kimleri göreceğini ${cfg.cost("filter_hours")} saat boyunca filtrele."
    PaywallContext.City -> "Başka şehre\ngöz at." to "Günde bir değişiklik ücretsiz, sonrası ${cfg.cost("cost_city_change")} kredi."
    PaywallContext.First, PaywallContext.General -> "İlk adımı\nsen at." to "Eşleşmeyi beklemeden tek mesaj gönder."
  }
}

/** Fayda çizimleri (prototip .ill): kendi karen varsa onu kullanır. */
@Composable
private fun Illustration(c: PaywallContext, app: AppModel) {
  Box(Modifier.fillMaxSize().clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
    when (c) {
      PaywallContext.Message -> {
        Bubble("Yarın Moda'da mısın?", false, Modifier.offset((-60).dp, (-70).dp))
        Bubble("Evet, sen de gel", true, Modifier.offset(50.dp, (-5).dp))
        Bubble("Kaçta?", false, Modifier.offset((-80).dp, 60.dp))
        Coin(Modifier.offset(110.dp, 70.dp)) { Text("${app.config.cost("cost_message")}", style = Typo.display(22f), color = Palette.accentInk) }
      }
      PaywallContext.Boost -> {
        val xs = listOf(-100, 100, -100, 100); val ys = listOf(-60, -60, 60, 60)
        for (i in 0..3) Tile(app, 74.dp, 98.dp, false, Modifier.offset(xs[i].dp, ys[i].dp).graphicsLayer { alpha = 0.35f })
        Box(Modifier.rotate(-4f)) {
          Tile(app, 130.dp, 172.dp, true)
          Tag(Modifier.padding(8.dp))
        }
      }
      PaywallContext.Life -> {
        Box(Modifier.size(210.dp), contentAlignment = Alignment.Center) {
          Canvas(Modifier.fillMaxSize()) {
            val w = 6.dp.toPx(); val sz = Size(size.width - w, size.height - w)
            drawArc(Palette.line, 0f, 360f, false, Offset(w / 2, w / 2), sz, style = Stroke(w))
            drawArc(Palette.accent, -90f, 288f, false, Offset(w / 2, w / 2), sz, style = Stroke(w, cap = StrokeCap.Round))
          }
          Box(Modifier.padding(18.dp).clip(CircleShape)) { Tile(app, 174.dp, 174.dp, true) }
        }
        Coin(Modifier.offset(100.dp, (-90).dp).width(84.dp)) { Text("+${app.config.cost("life_extend_hours")} sa", style = Typo.display(17f), color = Palette.accentInk) }
      }
      PaywallContext.Filter -> {
        FakeChip("Herkes", false, Modifier.offset((-70).dp, (-70).dp).rotate(-5f))
        FakeChip("Kadınlar", true, Modifier.rotate(3f))
        FakeChip("Erkekler", false, Modifier.offset((-40).dp, 75.dp).rotate(-2f))
        Coin(Modifier.offset(110.dp, (-80).dp)) { Icon(Icons.Outlined.FilterList, null, tint = Palette.accentInk) }
      }
      PaywallContext.City -> {
        FakeChip("İzmir", false, Modifier.offset((-90).dp, (-70).dp).rotate(-6f))
        FakeChip("Ankara", true, Modifier.offset((-10).dp, 0.dp).rotate(3f))
        FakeChip("Eskişehir", false, Modifier.offset(60.dp, 80.dp).rotate(-3f))
        Coin(Modifier.offset(110.dp, (-85).dp)) { Icon(Icons.Outlined.Place, null, tint = Palette.accentInk) }
      }
      PaywallContext.First, PaywallContext.General -> {
        Box(Modifier.offset((-50).dp, (-10).dp).rotate(-5f)) { Tile(app, 150.dp, 200.dp, false) }
        Bubble("Selam, karen çok iyi", true, Modifier.offset(60.dp, 80.dp), 17f)
      }
    }
  }
}

@Composable
private fun Bubble(text: String, out: Boolean, modifier: Modifier, size: Float = 15f) {
  Text(
    text, style = Typo.body(size), color = if (out) Palette.accentInk else Palette.paper,
    modifier = modifier.clip(RoundedCornerShape(18.dp)).background(if (out) Palette.accent else Palette.raised).padding(horizontal = 14.dp, vertical = 10.dp),
  )
}

@Composable
private fun Coin(modifier: Modifier, content: @Composable () -> Unit) {
  Box(modifier.sizeIn(minWidth = 56.dp, minHeight = 56.dp).clip(CircleShape).background(Palette.accent), contentAlignment = Alignment.Center) { content() }
}

@Composable
private fun FakeChip(text: String, on: Boolean, modifier: Modifier) {
  Text(
    text, style = Typo.body(if (on) 19f else 15f, FontWeight.SemiBold), color = if (on) Palette.accentInk else Palette.paper,
    modifier = modifier.clip(CircleShape).background(if (on) Palette.accent else Palette.surface)
      .then(if (on) Modifier else Modifier.border(1.dp, Palette.line, CircleShape))
      .padding(horizontal = if (on) 24.dp else 16.dp, vertical = if (on) 14.dp else 10.dp),
  )
}

@Composable
private fun Tag(modifier: Modifier) {
  Text(
    "Öne çıkarıldı", style = Typo.body(11f, FontWeight.SemiBold), color = Palette.accentInk,
    modifier = modifier.clip(CircleShape).background(Palette.accent).padding(horizontal = 7.dp, vertical = 3.dp),
  )
}

@Composable
private fun Tile(app: AppModel, width: Dp, height: Dp, own: Boolean, modifier: Modifier = Modifier) {
  val p = app.activePhoto
  Box(modifier.size(width, height).clip(RoundedCornerShape(10.dp))) {
    if (own && p != null) RemoteImage(p.thumbPath, Modifier.fillMaxSize())
    else Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Color(0xFF5A4034), Color(0xFF1F1815)))))
  }
}

