package com.omegadijital.unposed.features.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.PhoneIphone
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.BuildConfig
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.Backend
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.Wordmark
import io.github.jan.supabase.auth.auth
import kotlinx.coroutines.launch

/**
 * Giriş: Apple ve Google (#6). Google kimlik bilgileri gelene kadar ikisi de çalışmaz; hata ayıklama derlemesinde
 * yerel sunucuya geçici bir geliştirici girişi vardır. Yayın derlemesinde görünmez (BuildConfig.DEBUG).
 */
@Composable
fun SignInScreen() {
  val app = LocalApp.current
  var busy by remember { mutableStateOf(false) }
  Column(Modifier.fillMaxSize().padding(horizontal = 24.dp).padding(top = 48.dp, bottom = 16.dp)) {
    com.omegadijital.unposed.design.Logo()
    Spacer(Modifier.weight(1f))
    Text("Tek dokunuşla içeridesin.", style = Typo.display(38f), color = Palette.paper, modifier = Modifier.padding(bottom = 12.dp))
    Text(
      "Şifre yok, form yok. Hesabın yalnızca seni tanımak için.", style = Typo.body(15f), color = Palette.muted,
      modifier = Modifier.padding(bottom = 28.dp),
    )
    // Android'de Google birincil (iOS'ta Apple birincil). Apple ile giriş Android'de web akışıyla gelir.
    PillButton("Google ile devam et", Modifier.fillMaxWidth(), PillKind.Paper, icon = Icons.Outlined.AccountCircle, enabled = !busy) {
      app.show("Google ile giriş henüz bağlanmadı.")
    }
    PillButton("Apple ile devam et", Modifier.fillMaxWidth().padding(top = 12.dp), PillKind.Ghost, icon = Icons.Outlined.PhoneIphone, enabled = !busy) {
      app.show("Apple ile giriş henüz bağlanmadı.")
    }
    if (BuildConfig.DEBUG) DevSignInButton(busy) { busy = it }
    Text(
      buildAnnotatedString {
        append("Devam ederek 18 yaşından büyük olduğunu beyan eder, ")
        withStyle(SpanStyle(textDecoration = TextDecoration.Underline)) { append("Kullanım Şartları") }
        append("'nı ve ")
        withStyle(SpanStyle(textDecoration = TextDecoration.Underline)) { append("Topluluk Kuralları") }
        append("'nı kabul edersin.")
      },
      style = Typo.body(12.5f).copy(lineHeight = Typo.body(12.5f).fontSize * 1.5f), color = Palette.muted,
      modifier = Modifier.padding(top = 18.dp),
    )
  }
}

/**
 * GEÇİCİ geliştirici girişi: yerel Supabase'te anonim oturum açar (supabase/config.toml'da yalnızca yerelde açık).
 * Google girişi bağlanınca kaldırılır.
 */
@Composable
private fun DevSignInButton(busy: Boolean, setBusy: (Boolean) -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  Column(
    Modifier.padding(top = 12.dp).fillMaxWidth().heightIn(min = 56.dp).clip(CircleShape)
      .drawBehind {
        drawRoundRect(
          Palette.accent, cornerRadius = CornerRadius(size.height / 2),
          style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
        )
      }
      .clickable(enabled = !busy) {
        setBusy(true)
        scope.launch {
          try { Backend.client.auth.signInAnonymously() } catch (e: Throwable) { app.show(AppError.from(e).description) }
          setBusy(false)
        }
      }
      .padding(vertical = 8.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = androidx.compose.foundation.layout.Arrangement.Center,
  ) {
    if (busy) CircularProgressIndicator(color = Palette.paper, strokeWidth = 2.dp, modifier = Modifier.padding(4.dp))
    else {
      Text("Geliştirici girişi", style = Typo.body(15f, FontWeight.SemiBold), color = Palette.paper)
      Text("Yalnızca hata ayıklama derlemesi · yerel sunucu", style = Typo.body(11.5f), color = Palette.muted)
    }
  }
}

