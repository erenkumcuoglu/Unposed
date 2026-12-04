package com.omegadijital.unposed.features.camera

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Matrix
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.FlipCameraAndroid
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import com.omegadijital.unposed.BuildConfig
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.MediaStore
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.RoundIconButton
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.pressable
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Kamera: çek → cihazda kontrol → Yeniden çek / Paylaş. Galeri kapalı (CameraX, depolama izni yok).
 * Sohbetten açılınca kare akışa değil sohbete gider (chatSend).
 */
@Composable
fun CameraScreen(onClose: () -> Unit, chatSend: (suspend (FramePipeline.Output) -> Unit)? = null) {
  val app = LocalApp.current
  val context = LocalContext.current
  val lifecycle = LocalLifecycleOwner.current
  val scope = rememberCoroutineScope()
  var access by remember { mutableStateOf<Boolean?>(null) }
  var shot by remember { mutableStateOf<FramePipeline.Output?>(null) }
  var busy by remember { mutableStateOf(false) }
  var rejection by remember { mutableStateOf<String?>(null) }
  var front by remember { mutableStateOf(true) }
  var hasCamera by remember { mutableStateOf(true) }
  var sampleSeed by remember { mutableIntStateOf((0..999).random()) }
  var mood by remember { mutableStateOf<com.omegadijital.unposed.core.Mood?>(null) }
  var caption by remember { mutableStateOf("") }
  val flash = remember { Animatable(0f) }
  val capture = remember { ImageCapture.Builder().setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY).build() }
  val previewView = remember { PreviewView(context).apply { scaleType = PreviewView.ScaleType.FILL_CENTER; implementationMode = PreviewView.ImplementationMode.COMPATIBLE } }
  val useSample = BuildConfig.DEBUG && !hasCamera

  BackHandler { onClose() }

  val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { access = it }
  LaunchedEffect(Unit) {
    if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) access = true
    else launcher.launch(Manifest.permission.CAMERA)
  }

  // Kamerayı bağla / çevir
  DisposableEffect(access, front) {
    var provider: ProcessCameraProvider? = null
    if (access == true) {
      val future = ProcessCameraProvider.getInstance(context)
      future.addListener({
        val p = future.get(); provider = p
        val selector = if (front) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
        val available = runCatching { p.hasCamera(selector) }.getOrDefault(false)
        val any = available || runCatching { p.hasCamera(if (front) CameraSelector.DEFAULT_BACK_CAMERA else CameraSelector.DEFAULT_FRONT_CAMERA) }.getOrDefault(false)
        hasCamera = any
        if (!available) { if (any) front = !front; return@addListener }
        val preview = Preview.Builder().build().also { it.surfaceProvider = previewView.surfaceProvider }
        runCatching { p.unbindAll(); p.bindToLifecycle(lifecycle, selector, preview, capture) }.onFailure { hasCamera = false }
      }, ContextCompat.getMainExecutor(context))
    }
    onDispose { provider?.unbindAll() }
  }

  suspend fun take() {
    busy = true
    scope.launch { flash.snapTo(0.9f); flash.animateTo(0f, tween(500)) }
    val image: Bitmap = try {
      if (useSample) SampleFrame.make(sampleSeed) else capture.takeBitmap(context, mirror = front)
    } catch (e: Throwable) {
      rejection = "Kare çekilemedi. Yeniden dene."; busy = false; return
    }
    try {
      shot = withContext(Dispatchers.Default) { FramePipeline.process(image) }
      rejection = null
    } catch (e: FramePipeline.Rejection) {
      rejection = "Kare çok karanlık ya da boş. Yeniden çek."
      shot = null
    }
    busy = false
  }

  fun retake() { shot = null; rejection = null; mood = null; caption = ""; sampleSeed = (0..999).random() }

  suspend fun publish() {
    val s = shot ?: return
    val me = app.profile?.id ?: return
    if (chatSend == null && com.omegadijital.unposed.core.ContactFilter.containsContact(caption)) { app.show(com.omegadijital.unposed.core.ContactFilter.MESSAGE); return }
    busy = true
    if (chatSend != null) {
      try { chatSend(s); onClose() } catch (_: Throwable) {}
      busy = false
      return
    }
    val id = UUID.randomUUID().toString()
    try {
      Api.uploadPhoto(id, me, s.full, s.thumb)
      val before = app.state?.balance ?: 0
      var state = Api.createPhoto(id, s.check)
      val n = caption.trim()
      if (mood != null || n.isNotEmpty()) {
        // Not yazılamazsa kare yine yayında kalır; kullanıcı Profil'den ekleyebilir.
        runCatching { Api.setCaption(mood, n.ifEmpty { null }) }.getOrNull()?.let { state = it }
      }
      state.activePhoto?.let { p -> MediaStore.store(s.preview, p.path); MediaStore.store(s.thumbBitmap, p.thumbPath) }
      app.apply(state)
      // Ürünün ana eylemi (app-profile.yaml → metrics.core_action: anlık fotoğraf yayınlandı).
      com.omegadijital.unposed.core.Analytics.track("core_action_completed", mapOf("action" to "photo_posted"))
      com.omegadijital.unposed.core.AdMeasurement.photoPosted()
      // Bildirim izni açılışta değil, ilk kare paylaşıldıktan sonra sorulur (bildirim-tasarim.md).
      if (com.omegadijital.unposed.core.Push.configured && !com.omegadijital.unposed.core.Push.permitted(context) &&
        !context.getSharedPreferences("unposed", 0).getBoolean("notifications.asked", false)) app.askPushPermission = true
      onClose()
      val reward = state.balance - before
      app.show(if (reward > 0) "Karen yayında. Davet ödülü: $reward kredi hesabında." else "Karen yayında. 24 saat boyunca akışta.")
    } catch (e: Throwable) {
      app.show(AppError.from(e).description)
    }
    busy = false
  }

  val note = when {
    chatSend != null -> "Sohbete yalnızca şimdi çektiğin kare gider."
    app.activePhoto != null -> "Yeni kare, şu anki karenin yerini alır."
    else -> "Bu kare 24 saat profil fotoğrafın olur ve akışa düşer."
  }

  Box(Modifier.fillMaxSize().background(Palette.ink)) {
    // Önizleme
    val current = shot
    when {
      current != null -> Image(current.preview.asImageBitmap(), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
      useSample -> Image(remember(sampleSeed) { SampleFrame.make(sampleSeed) }.asImageBitmap(), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
      access == false -> Column(
        Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally,
      ) {
        Text("Kameraya erişim kapalı.", style = Typo.display(24f), color = Palette.paper)
        Text("Kare paylaşmak için Ayarlar'dan kamerayı aç.", style = Typo.body(15f), color = Palette.muted, textAlign = TextAlign.Center)
        PillButton("Ayarlar'ı aç", Modifier.width(200.dp), PillKind.Ghost, height = 46.dp) { openAppSettings(context) }
      }
      access == true -> AndroidView({ previewView }, Modifier.fillMaxSize())
    }
    Box(Modifier.fillMaxSize().graphicsLayer { alpha = flash.value }.background(Color.White))

    Column(Modifier.fillMaxSize().safeDrawingPadding()) {
      Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        RoundIconButton(Icons.Outlined.Close, "Kapat") { onClose() }
        Spacer(Modifier.weight(1f))
        Box(
          Modifier.height(36.dp).clip(CircleShape).background(Palette.surface).border(1.dp, Palette.line, CircleShape).padding(horizontal = 13.dp),
          contentAlignment = Alignment.Center,
        ) { Text("Galeri kapalı", style = Typo.body(13.5f, FontWeight.Medium), color = Palette.paper) }
      }
      if (useSample) {
        Box(Modifier.fillMaxWidth().padding(top = 10.dp), contentAlignment = Alignment.Center) {
          Text(
            "Emülatör: kamera yok, örnek kare kullanılıyor", style = Typo.body(12f, FontWeight.SemiBold), color = Palette.accentInk,
            modifier = Modifier.clip(CircleShape).background(Palette.accent).padding(horizontal = 10.dp, vertical = 5.dp),
          )
        }
      }
      Spacer(Modifier.weight(1f))
      rejection?.let { CheckBanner(it, ok = false) } ?: run {
        if (shot != null) {
          CheckBanner("Cihazında kontrol edildi, kare uygun.", ok = true)
          if (chatSend == null) Box(Modifier.padding(bottom = 12.dp)) { CaptionComposer(mood, { mood = it }, caption, { caption = it }) }
        }
      }
      Box(Modifier.padding(horizontal = 18.dp).padding(bottom = 20.dp)) {
        if (shot == null) {
          Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
              val enabled = (access == true || useSample) && !busy
              Box(
                Modifier.size(78.dp).pressable(enabled, scaleTo = 0.92f) { scope.launch { take() } }
                  .border(4.dp, Palette.paper, CircleShape).padding(9.dp).clip(CircleShape).background(Palette.paper)
                  .semantics { contentDescription = "Çek" }
              )
              if (!useSample && access == true) {
                Box(Modifier.align(Alignment.CenterEnd)) {
                  RoundIconButton(Icons.Outlined.FlipCameraAndroid, "Kamerayı çevir") { front = !front }
                }
              }
            }
            Text(
              note, style = Typo.body(13f).copy(shadow = androidx.compose.ui.graphics.Shadow(Color.Black, blurRadius = 12f)), color = Palette.paper.copy(alpha = 0.9f), textAlign = TextAlign.Center,
              modifier = Modifier.shadow(0.dp),
            )
          }
        } else {
          Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PillButton("Yeniden çek", Modifier.weight(1f), PillKind.Ghost, enabled = !busy) { retake() }
            PillButton(if (chatSend == null) "Paylaş" else "Gönder", Modifier.weight(1f), PillKind.Accent, busy = busy) { scope.launch { publish() } }
          }
        }
      }
    }
  }
}

@Composable
private fun CheckBanner(text: String, ok: Boolean) {
  Row(
    Modifier.padding(horizontal = 18.dp).padding(bottom = 14.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp))
      .background(Palette.surface.copy(alpha = 0.8f)).padding(horizontal = 14.dp, vertical = 10.dp),
    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
  ) {
    Icon(if (ok) Icons.Outlined.CheckCircle else Icons.Outlined.WarningAmber, null, tint = if (ok) Palette.ok else Palette.danger, modifier = Modifier.size(18.dp))
    Text(text, style = Typo.body(13f), color = Palette.paper)
  }
}

fun openAppSettings(context: Context) {
  context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)))
}

/** Kareyi belleğe çeker, yönünü düzeltir; ön kamerada aynalar (iOS ile aynı: ön kamera görüntüsü aynalı). */
private suspend fun ImageCapture.takeBitmap(context: Context, mirror: Boolean): Bitmap = suspendCancellableCoroutine { cont ->
  takePicture(ContextCompat.getMainExecutor(context), object : ImageCapture.OnImageCapturedCallback() {
    override fun onCaptureSuccess(image: ImageProxy) {
      try {
        val raw = image.toBitmap()
        val m = Matrix().apply {
          postRotate(image.imageInfo.rotationDegrees.toFloat())
          if (mirror) postScale(-1f, 1f)
        }
        cont.resume(Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true))
      } catch (e: Throwable) { cont.resumeWithException(e) } finally { image.close() }
    }
    override fun onError(exception: ImageCaptureException) { cont.resumeWithException(exception) }
  })
}
