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
    setContent {
      MaterialTheme(colorScheme = darkColorScheme(primary = Palette.accent, background = Palette.ink, surface = Palette.surface)) {
        CompositionLocalProvider(LocalApp provides model, LocalScreenRecording provides recording.value) { RootScreen() }
      }
    }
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
