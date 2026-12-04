package com.omegadijital.unposed.app

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.omegadijital.unposed.design.EmptyCard
import com.omegadijital.unposed.design.Motion
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.pressable
import com.omegadijital.unposed.features.MainScreen
import com.omegadijital.unposed.features.camera.CameraScreen
import com.omegadijital.unposed.features.credits.CelebrationScreen
import com.omegadijital.unposed.features.credits.PaywallScreen
import com.omegadijital.unposed.features.onboarding.AppLockOfferScreen
import com.omegadijital.unposed.features.onboarding.LocationAskScreen
import com.omegadijital.unposed.features.onboarding.LockScreen
import com.omegadijital.unposed.features.onboarding.HomeCityScreen
import com.omegadijital.unposed.features.onboarding.SetupScreen
import com.omegadijital.unposed.features.onboarding.SignInScreen
import com.omegadijital.unposed.features.onboarding.SplashScreen
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun RootScreen() {
  val app = LocalApp.current
  Box(Modifier.fillMaxSize().background(Palette.ink)) {
    AnimatedContent(app.phase, transitionSpec = { fadeIn(Motion.ease()) togetherWith fadeOut(Motion.ease(300)) }, label = "phase") { phase ->
      Box(Modifier.fillMaxSize().then(if (phase == Phase.Main || phase == Phase.Location) Modifier else Modifier.safeDrawingPadding())) {
        when (phase) {
          Phase.Loading -> CircularProgressIndicator(Modifier.align(Alignment.Center), color = Palette.muted)
          Phase.Misconfigured -> EmptyCard(
            "Sunucu ayarı eksik.", "Bu derlemenin Supabase adresi boş. android/release.properties dosyasını doldur (örnek: release.properties.example).",
            Modifier.align(Alignment.Center).padding(24.dp),
          )
          Phase.Splash -> SplashScreen()
          Phase.SignIn -> SignInScreen()
          Phase.Setup -> SetupScreen()
          Phase.AppLockOffer -> AppLockOfferScreen()
          Phase.Location -> LocationAskScreen()
          Phase.PickCity -> HomeCityScreen()
          Phase.Main -> MainScreen()
        }
      }
    }
    PushPermissionAsk()
    if (app.inviteOpen && app.phase == Phase.Main) com.omegadijital.unposed.features.credits.InviteSheet { app.inviteOpen = false }
    AnimatedVisibility(app.cameraOpen, enter = slideInVertically(Motion.ease(450)) { it }, exit = slideOutVertically(Motion.ease(350)) { it }) {
      CameraScreen(onClose = { app.cameraOpen = false })
    }
    AnimatedVisibility(app.paywall != null, enter = slideInVertically(Motion.ease()) { it }, exit = slideOutVertically(Motion.ease(350)) { it }) {
      val last = remember { app.paywall }
      (app.paywall ?: last)?.let { PaywallScreen(it) }
    }
    AnimatedVisibility(app.celebration != null, enter = fadeIn(Motion.ease()), exit = fadeOut(Motion.ease())) {
      val last = remember { app.celebration }
      (app.celebration ?: last)?.let { CelebrationScreen(it) }
    }
    // Reklam ölçümü rızası: kayıt bitip ana ekrana gelindikten sonra bir kez (kimlik girilmemişse hiç görünmez).
    var adAskReady by remember { mutableStateOf(false) }
    LaunchedEffect(app.phase) { if (app.phase == Phase.Main) { delay(1000); adAskReady = true } }
    AnimatedVisibility(
      app.phase == Phase.Main && (com.omegadijital.unposed.core.AdMeasurement.asking ||
        (adAskReady && com.omegadijital.unposed.core.AdMeasurement.shouldAsk)),
      enter = fadeIn(Motion.ease()), exit = fadeOut(Motion.ease()),
    ) { com.omegadijital.unposed.features.onboarding.AdConsentScreen() }
    ToastHost()
    if (app.lock.enabled && app.lock.locked) LockScreen()
  }

  // Uygulama kilidi: arka plana geçince kilitlenir, dönüşte bir kez sorar.
  val lifecycle = LocalLifecycleOwner.current
  DisposableEffect(lifecycle) {
    val obs = LifecycleEventObserver { _, e ->
      if (e == Lifecycle.Event.ON_STOP) app.lock.onStop()
      if (e == Lifecycle.Event.ON_START && app.lock.consumeAutoPrompt()) app.scope.launch { app.lock.unlock() }
      // Ayarlar'dan konum izni verip dönen kullanıcı için şehri konumdan bul.
      if (e == Lifecycle.Event.ON_RESUME && app.phase == Phase.PickCity && app.location.isAuthorized && !app.config.bool("manual_city_enabled")) {
        app.scope.launch { com.omegadijital.unposed.features.onboarding.locateAndOpenCamera(app) }
      }
    }
    lifecycle.lifecycle.addObserver(obs)
    onDispose { lifecycle.lifecycle.removeObserver(obs) }
  }
}

/** Bildirim balonu (prototip .toast). Her zaman en üstte. */
@Composable
private fun ToastHost() {
  val app = LocalApp.current
  val t = app.toast
  LaunchedEffect(t?.id) {
    if (t != null) { delay(3600); if (app.toast?.id == t.id) app.toast = null }
  }
  AnimatedVisibility(
    t != null, modifier = Modifier.statusBarsPadding().padding(top = 8.dp),
    enter = slideInVertically(Motion.ease()) { -it } + fadeIn(), exit = slideOutVertically(Motion.ease(300)) { -it } + fadeOut(),
  ) {
    val last = remember { t }
    val toast = t ?: last ?: return@AnimatedVisibility
    Row(
      Modifier.padding(horizontal = 16.dp).fillMaxWidth()
        .shadow(16.dp, RoundedCornerShape(18.dp), ambientColor = Color.Black, spotColor = Color.Black)
        .clip(RoundedCornerShape(18.dp)).background(Palette.paper).padding(horizontal = 16.dp, vertical = 13.dp),
      verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
      Text(toast.message, style = Typo.body(14f, FontWeight.Medium), color = Palette.ink, modifier = Modifier.weight(1f))
      toast.actionTitle?.let { title ->
        Text(
          title, style = Typo.body(14f, FontWeight.Bold), color = Palette.accentDeep,
          modifier = Modifier.pressable { app.toast = null; toast.action?.invoke() }.padding(4.dp),
        )
      }
    }
  }
}


/** İlk kareden sonra bir kez: Android 13+ sistem izni; eski sürümlerde izin gerekmez, belirteç doğrudan kaydedilir. */
@Composable
private fun PushPermissionAsk() {
  val app = LocalApp.current
  val context = androidx.compose.ui.platform.LocalContext.current
  val launcher = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { granted ->
    context.getSharedPreferences("unposed", 0).edit().putBoolean("notifications.asked", true).apply()
    if (granted) com.omegadijital.unposed.core.Push.register(context)
  }
  // Anahtar değişince LaunchedEffect iptal olurdu; bayrak snapshotFlow ile izlenir (chatRequest ile aynı yöntem).
  androidx.compose.runtime.LaunchedEffect(Unit) {
    androidx.compose.runtime.snapshotFlow { app.askPushPermission }.collect { ask ->
      if (!ask) return@collect
      app.askPushPermission = false
      // Kamera kapanıp "Karen yayında" görünsün diye kısa bekleme.
      kotlinx.coroutines.delay(1200)
      if (android.os.Build.VERSION.SDK_INT >= 33) launcher.launch(android.Manifest.permission.POST_NOTIFICATIONS)
      else com.omegadijital.unposed.core.Push.register(context)
    }
  }
}
