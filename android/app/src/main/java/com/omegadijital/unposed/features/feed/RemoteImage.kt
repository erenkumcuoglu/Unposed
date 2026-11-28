package com.omegadijital.unposed.features.feed

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import com.omegadijital.unposed.core.MediaStore
import com.omegadijital.unposed.design.Palette

/** Ekran kaydı sürüyor mu (Android 15+ geri çağrısı). Kayıtta başkalarının kareleri bulanık (#25). */
val LocalScreenRecording = compositionLocalOf { false }

/** Gizli depodaki bir kareyi süreli imzalı adresle yükler. Yükleme sırasında sıcak bir zemin gösterir. */
@Composable
fun RemoteImage(path: String, modifier: Modifier = Modifier, placeholder: String? = null, saturation: Float = 1f) {
  var image by remember(path) { mutableStateOf<Bitmap?>(MediaStore.cached(path)) }
  LaunchedEffect(path) { if (image == null) image = MediaStore.image(path) }
  val recording = LocalScreenRecording.current
  val shown = image ?: placeholder?.let { MediaStore.cached(it) }
  Box(modifier.background(Palette.raised).clipToBounds()) {
    if (shown != null) {
      Image(
        shown.asImageBitmap(), null,
        Modifier.fillMaxSize().then(if (recording && !MediaStore.isOwn(path)) Modifier.blur(28.dp) else Modifier),
        contentScale = ContentScale.Crop,
        colorFilter = if (saturation < 0.999f) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(saturation) }) else null,
      )
    }
  }
}
