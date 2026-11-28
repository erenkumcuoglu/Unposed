package com.omegadijital.unposed.features.onboarding

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.omegadijital.unposed.R
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.app.Phase
import com.omegadijital.unposed.design.Motion
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo

private data class Page(val title: String, val body: String, val cta: String)

private val pages = listOf(
  Page("Poz yok.\nŞimdi var.", "Galeri kapalı, filtre yok. Yalnızca şu an çektiğin kare paylaşılır.", "Devam"),
  Page("Tek kare,\n24 saat.", "Karen bir gün yayında kalır, sonra kaybolur. Yarın yeni bir an.", "Devam"),
  Page("Beğen, eşleş,\nkonuş.", "Karşılıklı beğeni sohbeti açar. Yazıştıkça sohbet açık kalır.", "Başla"),
)

/** Üç sayfalı splash: polaroid kolajı (INT-20261126-10 iskeleti). Metinler prototipten. */
@Composable
fun SplashScreen() {
  val app = LocalApp.current
  var page by remember { mutableIntStateOf(0) }
  Column(
    Modifier.fillMaxSize().padding(horizontal = 24.dp).padding(bottom = 16.dp)
      .pointerInput(Unit) {
        var total = 0f
        detectHorizontalDragGestures(onDragStart = { total = 0f }, onDragEnd = {
          if (total < -30 && page < 2) page++ else if (total > 30 && page > 0) page--
        }) { _, d -> total += d }
      },
  ) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
      Text(
        "Geç", style = Typo.body(15f, FontWeight.Medium), color = Palette.muted,
        modifier = Modifier.clip(CircleShape).clickable { app.phase = Phase.SignIn }.padding(12.dp),
      )
    }
    Collage(page, Modifier.weight(1f).fillMaxWidth())
    AnimatedContent(page, transitionSpec = { fadeIn(tween(300)) togetherWith fadeOut(tween(200)) }, label = "title") { p ->
      Column {
        Text(pages[p].title, style = Typo.display(44f).copy(lineHeight = Typo.display(44f).fontSize * 0.98f), color = Palette.paper)
        Text(
          pages[p].body, style = Typo.body(15f), color = Palette.muted,
          modifier = Modifier.heightIn(min = 44.dp).padding(top = 12.dp, bottom = 22.dp),
        )
      }
    }
    Row(Modifier.padding(bottom = 18.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
      repeat(3) { i ->
        val w by animateDpAsState(if (i == page) 32.dp else 16.dp, Motion.ease(), label = "dot")
        Box(Modifier.width(w).height(4.dp).clip(CircleShape).background(if (i == page) Palette.paper else Palette.line))
      }
    }
    PillButton(pages[page].cta, Modifier.fillMaxWidth(), kind = PillKind.Accent) {
      if (page < 2) page++ else app.phase = Phase.SignIn
    }
  }
}

private data class Place(val dx: Float = 0f, val dy: Float = 0f, val rot: Float = 0f, val scale: Float = 1f, val alpha: Float = 1f)

@Composable
private fun Collage(page: Int, modifier: Modifier) {
  BoxWithConstraints(modifier.clearAndSetSemantics { }) {
    val w = maxWidth; val h = maxHeight
    // CSS'teki sayfa dönüşümleri (iOS SplashView ile aynı)
    val a = when (page) { 1 -> Place(0.18f, 0.16f, 10f, 1.12f); 2 -> Place(-0.04f, 0.10f, -3f); else -> Place() }
    val b = when (page) { 1 -> Place(0.30f, -0.10f, 8f, alpha = 0.35f); 2 -> Place(-0.08f, 0.04f, 3f); else -> Place() }
    val c = when (page) { 1 -> Place(-0.40f, 0.30f, -12f, alpha = 0.35f); 2 -> Place(dy = 0.30f, alpha = 0f); else -> Place() }
    PlacedPolaroid("3 dk önce", 0.03f, w * 0.48f, w * 0.50f, h * 0.20f, 6f, b, 0f, R.drawable.splash_sea)
    PlacedPolaroid("az önce", 0.58f, w * 0.44f, w * 0.22f, h * 0.46f, -2f, c, 0f, R.drawable.splash_boat)
    PlacedPolaroid("şimdi · Kadıköy", 0.09f, w * 0.54f, w * 0.04f, h * 0.08f, -7f, a, if (page == 1) 2f else 0f, R.drawable.splash_now)
    val heart by animateFloatAsState(if (page == 2) 1f else 0.001f, tween(500, 200, Motion.easing), label = "heart")
    Box(
      Modifier.zIndex(3f).offset(x = w / 2 - 32.dp, y = h * 0.38f).size(64.dp)
        .graphicsLayer { scaleX = heart; scaleY = heart }.clip(CircleShape).background(Palette.accent),
      contentAlignment = Alignment.Center,
    ) { Icon(Icons.Filled.Favorite, null, tint = Palette.accentInk, modifier = Modifier.size(28.dp)) }
  }
}

@Composable
private fun PlacedPolaroid(caption: String, hue: Float, width: Dp, x: Dp, y: Dp, rot: Float, s: Place, z: Float, image: Int? = null) {
  val spec = tween<Float>(900, easing = Motion.easing)
  val dx by animateFloatAsState(s.dx, spec, label = "dx")
  val dy by animateFloatAsState(s.dy, spec, label = "dy")
  val r by animateFloatAsState(rot + s.rot, spec, label = "r")
  val sc by animateFloatAsState(s.scale, spec, label = "s")
  val al by animateFloatAsState(s.alpha, spec, label = "a")
  Polaroid(
    caption, hue, image,
    Modifier.zIndex(z).offset(x = x, y = y).width(width)
      .graphicsLayer {
        translationX = size.width * dx; translationY = size.height * dy
        rotationZ = r; scaleX = sc; scaleY = sc; alpha = al
      },
  )
}

/** Polaroid çerçevesi. Görseller Unsplash lisanslı örnek fotoğraflar (licenses/IMAGE_CREDITS.md); kullanıcı fotoğrafı değil. */
@Composable
fun Polaroid(caption: String, hue: Float, image: Int? = null, modifier: Modifier = Modifier) {
  Column(
    modifier.shadow(15.dp, RoundedCornerShape(4.dp), ambientColor = Color.Black, spotColor = Color.Black)
      .background(Palette.paper, RoundedCornerShape(4.dp)).padding(start = 8.dp, end = 8.dp, top = 8.dp),
  ) {
    Box(
      Modifier.fillMaxWidth().aspectRatio(4f / 5f).clip(RoundedCornerShape(2.dp)).background(
        Brush.linearGradient(listOf(Color.hsv(hue * 360f, 0.55f, 0.62f), Color.hsv(((hue + 0.05f) % 1f) * 360f, 0.7f, 0.2f)))
      )
    ) {
      if (image != null) androidx.compose.foundation.Image(
        androidx.compose.ui.res.painterResource(image), null, Modifier.matchParentSize(),
        contentScale = androidx.compose.ui.layout.ContentScale.Crop,
      )
    }
    Text(
      caption, style = Typo.body(11f, FontWeight.Medium), color = Color(0xFF5C5248),
      modifier = Modifier.padding(top = 6.dp, bottom = 8.dp, start = 2.dp),
    )
  }
}
