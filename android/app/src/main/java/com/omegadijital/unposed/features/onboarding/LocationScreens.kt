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
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.City
import com.omegadijital.unposed.design.Divider
import com.omegadijital.unposed.design.UnposedTextField
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.LaunchedEffect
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
    if (granted) locate() else app.phase = Phase.PickCity
  }

  Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
    MapIllustration()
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
      PillButton(if (app.config.bool("manual_city_enabled")) "Şehrimi kendim seçeyim" else "İzin verme", Modifier.fillMaxWidth().padding(top = 10.dp), PillKind.Ghost, enabled = !busy) {
        app.phase = Phase.PickCity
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
    app.phase = Phase.PickCity
  } catch (_: LocationService.Unavailable) {
    app.phase = Phase.PickCity
    app.show("Konumun alınamadı. Şehrini listeden seçebilirsin.")
  } catch (e: Throwable) {
    val err = AppError.from(e)
    // Türkiye dışından (ör. mağaza incelemesi) ya da il bulunamazsa: elle seçim.
    if (err.code == "outside_service_area") { app.phase = Phase.PickCity; app.show("Konumun Türkiye dışında görünüyor. Şehrini listeden seçebilirsin.") }
    else app.show(err.description)
  }
}

/**
 * Konumsuz kayıt (karar d27): izin vermeyen, konumu alınamayan ya da Türkiye dışında görünen kullanıcı ilini listeden
 * seçer. Yalnız kayıtta, bir kez; ev şehri sonradan değişmez (akışta başka şehirlere yine bakılabilir).
 */
@Composable
fun HomeCityScreen() {
  val app = LocalApp.current
  val context = LocalContext.current
  val scope = rememberCoroutineScope()
  var cities by remember { mutableStateOf<List<City>>(emptyList()) }
  var query by remember { mutableStateOf("") }
  var pick by remember { mutableStateOf<City?>(null) }
  var busy by remember { mutableStateOf(false) }
  val tr = remember { java.util.Locale("tr", "TR") }
  val collator = remember { java.text.Collator.getInstance(tr) }
  LaunchedEffect(Unit) { runCatching { Api.cities() }.getOrNull()?.let { cities = it.sortedWith { a, b -> collator.compare(a.name, b.name) } } }
  val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
    app.location.asked = true
    if (granted) scope.launch { busy = true; locateAndOpenCamera(app); busy = false }
  }
  val q = query.trim().lowercase(tr)
  val shown = if (q.isEmpty()) cities else cities.filter { it.name.lowercase(tr).contains(q) }
  // Sunucu ayarı (app_config.manual_city_enabled) kapalıysa liste gösterilmez; yalnız konum yolu kalır.
  val manual = app.config.bool("manual_city_enabled")

  Column(Modifier.fillMaxSize().padding(horizontal = 24.dp).padding(top = 48.dp, bottom = 16.dp)) {
    Text(if (manual) "Şehrini seç." else "Şehrini konumundan alalım.", style = Typo.display(38f), color = Palette.paper, modifier = Modifier.padding(bottom = 10.dp))
    Text(
      if (manual) "Akışın bu şehrin kareleriyle açılır. Bu seçim bir kez yapılır ve sonradan değişmez; akışta istediğin zaman başka şehirlere göz atabilirsin."
      else "Unposed sana şehrindeki kareleri gösterir. Yalnızca şehrin görünür, tam konumun saklanmaz.",
      style = Typo.body(15f), color = Palette.muted, modifier = Modifier.padding(bottom = 16.dp),
    )
    if (manual) UnposedTextField(query, { query = it }, "Şehir ara")
    else Spacer(Modifier.weight(1f))
    if (manual) LazyColumn(Modifier.weight(1f).fillMaxWidth().padding(top = 8.dp)) {
      items(shown, key = { it.id }) { c ->
        Column {
          Text(
            c.name, style = Typo.body(16f), color = Palette.paper,
            modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).clickable(enabled = !busy) { pick = c }.padding(vertical = 14.dp),
          )
          Divider()
        }
      }
    }
    PillButton("Konumumu kullan", Modifier.fillMaxWidth().padding(top = 12.dp), if (manual) PillKind.Ghost else PillKind.Accent, icon = Icons.Outlined.LocationOn, busy = busy) {
      val activity = context as? android.app.Activity
      val canAsk = activity?.shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION) == true || !app.location.asked
      when {
        app.location.isAuthorized -> scope.launch { busy = true; locateAndOpenCamera(app); busy = false }
        canAsk -> launcher.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
        // İzin kalıcı reddedildiyse sistem penceresi çıkmaz: uygulama ayarları açılır.
        else -> context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)))
      }
    }
  }

  pick?.let { c ->
    AlertDialog(
      onDismissRequest = { pick = null },
      containerColor = Palette.surface,
      title = { Text("Ev şehrin ${c.name} olsun mu?", style = Typo.display(22f), color = Palette.paper) },
      text = { Text("Ev şehrin sonradan değiştirilemez.", style = Typo.body(15f), color = Palette.muted) },
      confirmButton = {
        TextButton({
          pick = null; busy = true
          scope.launch {
            try {
              app.apply(Api.setHomeCity(c.id))
              if (app.phase == Phase.Main) { app.cameraOpen = true; app.show("Şehrin ${c.name} olarak ayarlandı.") }
            } catch (e: Throwable) { app.show(AppError.from(e).description) }
            busy = false
          }
        }) { Text("${c.name} olsun", color = Palette.accent, style = Typo.body(15f, androidx.compose.ui.text.font.FontWeight.SemiBold)) }
      },
      dismissButton = { TextButton({ pick = null }) { Text("Vazgeç", color = Palette.paper, style = Typo.body(15f)) } },
    )
  }
}
