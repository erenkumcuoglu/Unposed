package com.omegadijital.unposed.features.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.Gender
import com.omegadijital.unposed.design.FieldLabel
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Segmented
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.UnposedTextField
import kotlinx.coroutines.launch
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import java.time.ZoneId
import java.time.ZonedDateTime

/** Kayıt: ad, doğum tarihi (gün/ay/yıl; tam yaş 18+, d28), cinsiyet, isteğe bağlı davet kodu. Kurallar sunucuda da denetlenir (complete_onboarding). */
@Composable
fun SetupScreen() {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  val focus = LocalFocusManager.current
  var name by remember { mutableStateOf("") }
  var day by remember { mutableStateOf("") }
  var month by remember { mutableStateOf("") }
  var year by remember { mutableStateOf("") }
  val monthFocus = remember { FocusRequester() }
  val yearFocus = remember { FocusRequester() }
  var gender by remember { mutableStateOf<Gender?>(null) }
  var showInvite by remember { mutableStateOf(false) }
  var invite by remember { mutableStateOf("") }
  var error by remember { mutableStateOf("") }
  var busy by remember { mutableStateOf(false) }
  val inviteFocus = remember { FocusRequester() }
  // Yaş İstanbul gününe göre (sunucu da öyle hesaplar).
  val today = ZonedDateTime.now(ZoneId.of("Europe/Istanbul")).toLocalDate()

  fun submit() {
    val n = name.trim()
    if (n.isEmpty()) { error = "Adını yaz; profilinde bu görünecek."; return }
    val birth = if (year.length == 4) runCatching { java.time.LocalDate.of(year.toInt(), month.toInt(), day.toInt()) }.getOrNull() else null
    if (birth == null || birth.year < 1920 || birth.isAfter(today)) { error = "Doğum tarihini gün, ay ve yıl olarak yaz; örneğin 07 03 2001."; return }
    if (java.time.Period.between(birth, today).years < 18) { error = "Unposed yalnızca 18 yaş ve üzeri içindir."; return }
    val g = gender ?: run { error = "Cinsiyet seçeneklerinden birine dokun."; return }
    error = ""; busy = true; focus.clearFocus()
    scope.launch {
      try {
        val code = invite.trim()
        val state = Api.completeOnboarding(n, birth.toString(), g, code.ifEmpty { null })
        com.omegadijital.unposed.core.AdMeasurement.registrationCompleted()
        app.apply(state)
      } catch (e: Throwable) {
        error = AppError.from(e).description ?: ""
      }
      busy = false
    }
  }

  Column(Modifier.fillMaxSize().imePadding().padding(horizontal = 24.dp).padding(bottom = 16.dp)) {
    Column(
      Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 48.dp),
      verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
      Text("Üç bilgi, sonra kamera.", style = Typo.display(34f), color = Palette.paper)
      Text("Profilin bundan ibaret. Gerisini karen anlatır.", style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(bottom = 8.dp))
      FieldLabel("Adın") {
        UnposedTextField(name, { name = it.take(34); error = "" }, "Zeynep")
      }
      FieldLabel("Doğum tarihin") {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
          // Gün ve ay iki hane dolunca sonraki alana geçer (iOS ile aynı).
          Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            UnposedTextField(
              day, { v -> day = v.filter(Char::isDigit).take(2); error = ""; if (day.length == 2) monthFocus.requestFocus() }, "Gün",
              modifier = Modifier.width(88.dp), keyboard = KeyboardType.Number, onIme = { monthFocus.requestFocus() },
            )
            UnposedTextField(
              month, { v -> month = v.filter(Char::isDigit).take(2); error = ""; if (month.length == 2) yearFocus.requestFocus() }, "Ay",
              modifier = Modifier.width(88.dp).focusRequester(monthFocus), keyboard = KeyboardType.Number, onIme = { yearFocus.requestFocus() },
            )
            UnposedTextField(
              year, { v -> year = v.filter(Char::isDigit).take(4); error = "" }, "Yıl",
              modifier = Modifier.weight(1f).focusRequester(yearFocus), keyboard = KeyboardType.Number,
              imeAction = ImeAction.Done, onIme = { focus.clearFocus() },
            )
          }
          Text("Profilinde yalnızca yaşın görünür.", style = Typo.body(13f), color = Palette.muted)
        }
      }
      FieldLabel("Cinsiyetin") {
        Segmented(Gender.entries, gender, { it.label }) { gender = it; error = "" }
      }
      if (showInvite) {
        FieldLabel("Davet kodu") {
          UnposedTextField(
            invite, { v -> invite = v.uppercase().filter(Char::isLetterOrDigit).take(8); error = "" }, "7K2M",
            modifier = Modifier.focusRequester(inviteFocus), capitalization = KeyboardCapitalization.Characters,
            imeAction = ImeAction.Done, onIme = { focus.clearFocus() },
          )
        }
        LaunchedEffect(Unit) { inviteFocus.requestFocus() }
      } else {
        Text(
          "Davet kodun var mı?", style = Typo.body(14f).copy(textDecoration = TextDecoration.Underline), color = Palette.muted,
          modifier = Modifier.heightIn(min = 44.dp).clickable { showInvite = true }.padding(vertical = 12.dp),
        )
      }
      Text(error, style = Typo.body(13f), color = Palette.danger, modifier = Modifier.heightIn(min = 20.dp))
    }
    PillButton("Kameraya geç", Modifier.fillMaxWidth(), PillKind.Accent, busy = busy) { submit() }
  }
}
