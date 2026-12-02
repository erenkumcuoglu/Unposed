package com.omegadijital.unposed

import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.fragment.app.FragmentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.RootScreen
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.features.feed.LocalScreenRecording
import android.content.Intent
import com.omegadijital.unposed.core.Backend
import io.github.jan.supabase.auth.handleDeeplinks
import java.util.function.Consumer

class MainActivity : FragmentActivity() {
  private val recording = mutableStateOf(false)
  private val recordingCallback = Consumer<Int> { state ->
    recording.value = Build.VERSION.SDK_INT >= 35 && state == WindowManager.SCREEN_RECORDING_STATE_VISIBLE
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    installSplashScreen()
    // Uygulama yalnızca koyu temada (iOS: UIUserInterfaceStyle = Dark).
    enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
    super.onCreate(savedInstanceState)
    val model = (application as UnposedApplication).model
    model.lock.attach(this)
    handleAuthLink(intent)
    handlePush(intent)
    setContent {
      MaterialTheme(colorScheme = darkColorScheme(primary = Palette.accent, background = Palette.ink, surface = Palette.surface)) {
        CompositionLocalProvider(LocalApp provides model, LocalScreenRecording provides recording.value) { RootScreen() }
      }
    }
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    handleAuthLink(intent)
    handlePush(intent)
  }

  /**
   * Bildirime dokunma: mesaj ve eşleşme karşı kişinin sohbetini, beğeni Erişim'i açar.
   * Uygulama açıkken gösterilen bildirim push_kind/push_user taşır; arka planda sistemin gösterdiği bildirim FCM data alanlarını
   * (kind, other_id) doğrudan extra olarak verir.
   */
  private fun handlePush(intent: Intent?) {
    val extras = intent?.extras ?: return
    val kind = extras.getString(com.omegadijital.unposed.core.Push.EXTRA_KIND)?.let { runCatching { com.omegadijital.unposed.core.Push.Kind.valueOf(it) }.getOrNull() }
      ?: com.omegadijital.unposed.core.Push.kindOf(extras.getString("kind")) ?: return
    val user = extras.getString(com.omegadijital.unposed.core.Push.EXTRA_USER) ?: extras.getString("ref")?.takeIf { it.isNotBlank() }
    val model = (application as UnposedApplication).model
    when (kind) {
      com.omegadijital.unposed.core.Push.Kind.LIKE -> model.requestedTab = com.omegadijital.unposed.design.MainTab.Reach
      else -> if (user != null) model.openChat(user) else model.requestedTab = com.omegadijital.unposed.design.MainTab.Chats
    }
    intent.removeExtra(com.omegadijital.unposed.core.Push.EXTRA_KIND); intent.removeExtra("kind")
  }

  /** Apple ile Giriş dönüşü (unposed://auth-callback#access_token=…): oturumu Supabase'e verir. */
  private fun handleAuthLink(intent: Intent?) {
    if (intent?.data?.scheme == "unposed" && Backend.configured) Backend.client.handleDeeplinks(intent)
  }

  override fun onStart() {
    super.onStart()
    // Ekran kaydında başkalarının kareleri bulanık (#25). Ekran görüntüsü engeli yok (iOS ile aynı).
    if (Build.VERSION.SDK_INT >= 35) {
      val initial = windowManager.addScreenRecordingCallback(mainExecutor, recordingCallback)
      recordingCallback.accept(initial)
    }
  }

  override fun onStop() {
    if (Build.VERSION.SDK_INT >= 35) windowManager.removeScreenRecordingCallback(recordingCallback)
    super.onStop()
  }
}
