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
import java.time.ZoneId
import java.time.ZonedDateTime

/** Kayıt: ad, doğum yılı (18+), cinsiyet, isteğe bağlı davet kodu. Kurallar sunucuda da denetlenir (complete_onboarding). */
@Composable
fun SetupScreen() {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  val focus = LocalFocusManager.current
  var name by remember { mutableStateOf("") }
  var year by remember { mutableStateOf("") }
  var gender by remember { mutableStateOf<Gender?>(null) }
  var showInvite by remember { mutableStateOf(false) }
  var invite by remember { mutableStateOf("") }
  var error by remember { mutableStateOf("") }
  var busy by remember { mutableStateOf(false) }
  val inviteFocus = remember { FocusRequester() }
  val thisYear = ZonedDateTime.now(ZoneId.of("Europe/Istanbul")).year

  fun submit() {
    val n = name.trim()
    if (n.isEmpty()) { error = "Adını yaz; profilinde bu görünecek."; return }
    val y = year.toIntOrNull()
    if (y == null || y <= 1920 || y > thisYear) { error = "Doğum yılını dört haneli yaz, örneğin 2001."; return }
    if (thisYear - y < 18) { error = "Unposed yalnızca 18 yaş ve üzeri içindir."; return }
    val g = gender ?: run { error = "Cinsiyet seçeneklerinden birine dokun."; return }
    error = ""; busy = true; focus.clearFocus()
    scope.launch {
      try {
        val code = invite.trim()
        app.apply(Api.completeOnboarding(n, y, g, code.ifEmpty { null }))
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
      FieldLabel("Doğum yılın") {
        UnposedTextField(
          year, { v -> year = v.filter(Char::isDigit).take(4); error = "" }, "2001",
          keyboard = KeyboardType.Number, imeAction = ImeAction.Done, onIme = { focus.clearFocus() },
        )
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
      Text(error, style = Typo.body(13f), color = Color(0xFFFFB4A3), modifier = Modifier.heightIn(min = 20.dp))
    }
    PillButton("Kameraya geç", Modifier.fillMaxWidth(), PillKind.Accent, busy = busy) { submit() }
  }
}
