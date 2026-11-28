package com.omegadijital.unposed.features.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Fingerprint
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.AppLock
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.Wordmark
import kotlinx.coroutines.launch

private fun AppLock.icon() = if (methodName == "telefon şifresi") Icons.Outlined.Lock else Icons.Outlined.Fingerprint

/** İlk açılışta bir kez: uygulama kilidi istiyor musun? (iOS AppLockOfferView) */
@Composable
fun AppLockOfferScreen() {
  val app = LocalApp.current
  val lock = app.lock
  val scope = rememberCoroutineScope()
  var busy by remember { mutableStateOf(false) }
  fun finish() { lock.markAsked(); app.state?.let { app.apply(it) } }

  Column(Modifier.fillMaxSize().padding(horizontal = 24.dp)) {
    Spacer(Modifier.weight(1f))
    Icon(lock.icon(), null, tint = Palette.accent, modifier = Modifier.padding(bottom = 24.dp).size(58.dp))
    Text("Sohbetlerin\nsende kalsın.", style = Typo.display(44f), color = Palette.paper)
    Text(
      "Unposed'u her açtığında ${lock.methodName} sorulsun mu? Telefonun başkasının elindeyken kareler ve mesajlar görünmez.",
      style = Typo.body(16f), color = Palette.muted, modifier = Modifier.padding(top = 12.dp),
    )
    Spacer(Modifier.weight(1f))
    PillButton("${lock.methodTitle} ile kilitle", Modifier.fillMaxWidth(), PillKind.Accent, busy = busy) {
      busy = true
      scope.launch { lock.setEnabled(true); busy = false; finish() }
    }
    PillButton("Şimdi değil", Modifier.fillMaxWidth().padding(top = 10.dp), PillKind.Ghost, enabled = !busy) { finish() }
    Text(
      "Bunu istediğin zaman Profil'den değiştirebilirsin.", style = Typo.body(13f), color = Palette.muted, textAlign = TextAlign.Center,
      modifier = Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 8.dp),
    )
  }
}

/** Kilit ekranı: her şeyin üstünde (kamera, sohbet, ödeme duvarı dahil). */
@Composable
fun LockScreen() {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  BackHandler { }
  Box(Modifier.fillMaxSize().background(Palette.ink).safeDrawingPadding()) {
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
      Spacer(Modifier.weight(1f))
      com.omegadijital.unposed.design.Logo(40f)
      Text("Sohbetlerin kilitli.", style = Typo.body(16f), color = Palette.muted)
      Spacer(Modifier.weight(1f))
      PillButton(
        "${app.lock.methodTitle} ile aç", Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 24.dp),
        PillKind.Paper, icon = app.lock.icon(),
      ) { scope.launch { app.lock.unlock() } }
    }
  }
}
