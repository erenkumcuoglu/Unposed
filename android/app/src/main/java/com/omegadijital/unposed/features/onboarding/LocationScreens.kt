package com.omegadijital.unposed.features.onboarding

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.LocationOn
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.app.AppModel
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.Phase
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo
import kotlinx.coroutines.launch

/** Kayıttan sonra: "Şehrini konumundan alalım." Şehir sorulmaz; yaklaşık konumdan bulunur. */
@Composable
fun LocationAskScreen() {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var busy by remember { mutableStateOf(false) }

  fun locate() {
    busy = true
    scope.launch {
      locateAndOpenCamera(app)
      busy = false
    }
  }

  val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
    app.location.asked = true
    if (granted) locate() else app.phase = Phase.LocationWall
  }

  Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.6f)), contentAlignment = Alignment.BottomCenter) {
    Column(
      Modifier.fillMaxWidth().clip(RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)).background(Palette.surface)
        .navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 30.dp),
    ) {
      Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), contentAlignment = Alignment.Center) {
        Box(Modifier.width(36.dp).height(5.dp).clip(CircleShape).background(Palette.line))
      }
      Text("Şehrini konumundan alalım.", style = Typo.display(28f), color = Palette.paper)
      Text(
        "Profilinde yalnızca şehrin görünür. Tam konumun kimseyle paylaşılmaz.", style = Typo.body(15f), color = Palette.muted,
        modifier = Modifier.padding(top = 8.dp, bottom = 18.dp),
      )
      PillButton("Konumumu kullan", Modifier.fillMaxWidth().padding(top = 10.dp), PillKind.Accent, busy = busy) {
        if (app.location.isAuthorized) locate() else launcher.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
      }
      PillButton("İzin verme", Modifier.fillMaxWidth().padding(top = 10.dp), PillKind.Ghost, enabled = !busy) {
        app.phase = Phase.LocationWall
      }
    }
  }
}

/** Konumdan şehri bulur; prototipteki gibi ardından doğrudan kamerayı açar. */
suspend fun locateAndOpenCamera(app: AppModel) {
  try {
    app.updateCity(announce = true)
    if (app.phase == Phase.Main) app.cameraOpen = true
  } catch (_: LocationService.Denied) {
    app.phase = Phase.LocationWall
  } catch (_: LocationService.Unavailable) {
    app.show("Konumun alınamadı. Biraz sonra yeniden dene.")
  } catch (e: Throwable) {
    app.show(AppError.from(e).description)
  }
}

/** İzin verilmezse geçilemeyen açıklama ekranı; elle şehir girişi yok (karar 2026-11-27). */
@Composable
fun LocationWallScreen() {
  val app = LocalApp.current
  val context = LocalContext.current
  val scope = rememberCoroutineScope()
  val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
    app.location.asked = true
    if (granted) scope.launch { locateAndOpenCamera(app) }
  }
  Column(Modifier.fillMaxSize().padding(horizontal = 24.dp).padding(top = 48.dp, bottom = 16.dp)) {
    Box(Modifier.fillMaxWidth().height(250.dp).padding(top = 20.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
      val hues = listOf(0.05f, 0.6f, 0.1f)
      val rots = listOf(-8f, 3f, 9f)
      val xs = listOf(-100, 0, 100)
      val ys = listOf(30, 0, 44)
      for (i in 0..2) {
        Box(
          Modifier.offset(x = xs[i].dp, y = ys[i].dp).rotate(rots[i]).size(108.dp, 144.dp).clip(RoundedCornerShape(12.dp))
            .background(Brush.verticalGradient(listOf(Color.hsv(hues[i] * 360, 0.15f, 0.45f), Palette.raised)))
        )
      }
      Box(
        Modifier.offset(y = 30.dp).size(64.dp).clip(CircleShape).background(Palette.accent),
        contentAlignment = Alignment.Center,
      ) { Icon(Icons.Outlined.LocationOn, null, tint = Palette.accentInk, modifier = Modifier.size(28.dp)) }
    }
    Spacer(Modifier.weight(1f))
    Text("Konum olmadan akış açılmıyor.", style = Typo.display(38f), color = Palette.paper, modifier = Modifier.padding(bottom = 12.dp))
    Text(
      "Unposed sana şehrindeki kareleri gösterir; şehrini bilmeden akışı açamayız. Yalnızca şehrin görünür, tam konumun saklanmaz.",
      style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(bottom = 28.dp),
    )
    PillButton("Ayarlar'dan konuma izin ver", Modifier.fillMaxWidth(), PillKind.Accent) {
      val activity = context as? android.app.Activity
      val canAsk = activity?.shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION) == true || !app.location.asked
      if (canAsk) {
        launcher.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
      } else {
        context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)))
      }
    }
  }
}
