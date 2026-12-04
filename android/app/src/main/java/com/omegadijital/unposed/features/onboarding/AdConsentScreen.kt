package com.omegadijital.unposed.features.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.core.AdMeasurement
import com.omegadijital.unposed.core.Links
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo

/**
 * Rıza metinleri: legal/tr/acik-riza-metinleri.md → "Reklam ölçümü (kullanımda; 4 Aralık 2026)".
 * Sürüm: AdMeasurement.TEXT_VERSION. iOS'taki AdConsentText ile aynı tutulur.
 */
object AdConsentText {
  const val TITLE = "Bizi nereden\nbuldun?"
  const val INTRO = "Unposed'u Meta'da (Facebook, Instagram) ve TikTok'ta reklamla tanıtıyoruz. Hangi reklamın işe yaradığını ölçmek için, iznin olursa telefonundan bu iki şirkete şunlar gider:"
  val BULLETS = listOf(
    "uygulamanın açıldığı, kaydını tamamladığın, ilk kareni paylaştığın (karenin kendisi değil) ve kredi aldığında tutarı ve para birimi,",
    "reklam kimliğin, cihaz modelin, işletim sistemi sürümün ve IP adresin.",
  )
  val REST = listOf(
    "Adın, e-postan, karelerin, mesajların ve konumun gitmez. Uygulamada reklam göstermeyiz.",
    "Meta (Meta Platforms Ireland Ltd., İrlanda; Meta Platforms, Inc., ABD) ve TikTok (TikTok Technology Limited, İrlanda; TikTok Pte. Ltd., Singapur) bu bilgileri yurt dışında işler ve kendi gizlilik politikalarına göre saklar.",
    "İzin vermezsen hiçbir şey gitmez ve Unposed'u aynen kullanırsın. İznini istediğin an Profil → \"Reklam ölçümü\"nden geri alabilirsin. Ayrıntılar KVKK Aydınlatma Metni'nde.",
  )
  const val SENTENCE = "Yukarıda anlatılan bilgilerimin, Unposed'un reklam kampanyalarının ölçülmesi amacıyla işlenmesine ve bu amaçla Meta'ya ve TikTok'a yurt dışına aktarılmasına açık rıza veriyorum."
}

/**
 * Kayıttan sonra bir kez ve Profil → "Reklam ölçümü" açılırken: tam metin ve açık rıza. Android'de ATT gibi bir sistem
 * penceresi olmadığından karar burada verilir; "Evet, izin veriyorum" ve "Hayır" aynı görünürlükte.
 * Kayıt sonrasında geri tuşu karar sayılmaz; Profil'den açıldığında geri tuşu vazgeçer (rıza değişmez).
 */
@Composable
fun AdConsentScreen() {
  val uri = LocalUriHandler.current
  BackHandler { if (AdMeasurement.asking) AdMeasurement.cancelAsk() }
  Column(Modifier.fillMaxSize().background(Palette.ink).safeDrawingPadding().padding(horizontal = 24.dp)) {
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 32.dp)) {
      Icon(Icons.Outlined.BarChart, null, tint = Palette.accent, modifier = Modifier.padding(bottom = 20.dp).size(50.dp))
      Text(AdConsentText.TITLE, style = Typo.display(40f), color = Palette.paper)
      Text(AdConsentText.INTRO, style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(top = 14.dp))
      AdConsentText.BULLETS.forEach { b ->
        Row(Modifier.padding(top = 8.dp)) {
          Text("•", style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(end = 8.dp))
          Text(b, style = Typo.body(15f), color = Palette.muted)
        }
      }
      AdConsentText.REST.forEach { Text(it, style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(top = 12.dp)) }
      Text(
        "KVKK Aydınlatma Metni", style = Typo.body(15f), color = Palette.accent,
        modifier = Modifier.padding(top = 10.dp).clickable { uri.openUri(Links.KVKK) },
      )
      Text(AdConsentText.SENTENCE, style = Typo.body(15f), color = Palette.paper, modifier = Modifier.padding(top = 18.dp, bottom = 12.dp))
    }
    PillButton("Evet, izin veriyorum", Modifier.fillMaxWidth().padding(top = 8.dp), PillKind.Paper) { AdMeasurement.setEnabled(true) }
    PillButton("Hayır", Modifier.fillMaxWidth().padding(top = 10.dp), PillKind.Paper) { AdMeasurement.setEnabled(false) }
    Text(
      "İstediğin zaman Profil'den değiştirebilirsin.", style = Typo.body(13f), color = Palette.muted, textAlign = TextAlign.Center,
      modifier = Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 8.dp),
    )
  }
}
