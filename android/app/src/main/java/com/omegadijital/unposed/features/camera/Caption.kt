package com.omegadijital.unposed.features.camera

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.omegadijital.unposed.app.LocalApp
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.Mood
import com.omegadijital.unposed.design.Palette
import com.omegadijital.unposed.design.PillButton
import com.omegadijital.unposed.design.PillKind
import com.omegadijital.unposed.design.Typo
import com.omegadijital.unposed.design.monospacedDigits
import com.omegadijital.unposed.features.credits.UnposedSheet
import kotlinx.coroutines.launch

/** Kareye duygu ve kısa not (isteğe bağlı). Not kare başına bir kez yazılır, en fazla 140 karakter. */
@Composable
fun CaptionComposer(mood: Mood?, onMood: (Mood?) -> Unit, note: String, onNote: (String) -> Unit, onPhoto: Boolean = true, sidePadding: Int = 18) {
  val focus = LocalFocusManager.current
  val bg = if (onPhoto) Palette.surface.copy(alpha = 0.85f) else Palette.surface
  val blocked = remember(note) { com.omegadijital.unposed.core.ContactFilter.containsContact(note) }
  Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    Row(
      Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = sidePadding.dp),
      horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
      Mood.entries.forEach { m ->
        val on = mood == m
        Row(
          Modifier.height(36.dp).clip(CircleShape).background(if (on) Palette.paper else bg)
            .then(if (on) Modifier else Modifier.border(1.dp, Palette.line, CircleShape))
            .clickable { onMood(if (on) null else m) }.semantics { selected = on }
            .padding(horizontal = 11.dp),
          verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
          Text(m.emoji, fontSize = 18.sp)
          Text(m.label, style = Typo.body(13.5f, FontWeight.Medium), color = if (on) Palette.ink else Palette.paper)
        }
      }
    }
    val shape = RoundedCornerShape(16.dp)
    Row(
      Modifier.padding(horizontal = sidePadding.dp).fillMaxWidth().clip(shape).background(bg).border(1.dp, if (blocked) Palette.danger else Palette.line, shape)
        .padding(horizontal = 14.dp, vertical = 11.dp),
      verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
      BasicTextField(
        value = note, onValueChange = { onNote(it.replace("\n", " ").take(140)) },
        textStyle = Typo.body(15f).copy(color = Palette.paper), cursorBrush = SolidColor(Palette.accent), maxLines = 3,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
        modifier = Modifier.weight(1f),
        decorationBox = { inner ->
          Box {
            if (note.isEmpty()) Text("Şu an aklından ne geçiyor? (isteğe bağlı)", style = Typo.body(15f), color = Palette.placeholder)
            inner()
          }
        },
      )
      Text("${140 - note.length}", style = Typo.body(12f).monospacedDigits(), color = Palette.muted)
    }
    if (blocked) Text(
      com.omegadijital.unposed.core.ContactFilter.MESSAGE, style = Typo.body(12.5f, FontWeight.Medium), color = Palette.danger,
      modifier = Modifier.padding(horizontal = (sidePadding + 4).dp),
    )
  }
}

/** Karenin üstünde duygu etiketi: paper kapsül, shadow-toast. */
@Composable
fun MoodSticker(mood: Mood, modifier: Modifier = Modifier, compact: Boolean = false) {
  Row(
    modifier.height(if (compact) 26.dp else 36.dp)
      .shadow(16.dp, CircleShape, ambientColor = Color.Black, spotColor = Color.Black) // shadow-toast
      .clip(CircleShape).background(Palette.paper)
      .padding(PaddingValues(horizontal = if (compact) 5.dp else 13.dp))
      .clearAndSetSemantics { contentDescription = "Duygu: ${mood.label}" },
    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(if (compact) 0.dp else 6.dp),
  ) {
    Text(mood.emoji, fontSize = if (compact) 15.sp else 21.sp)
    if (!compact) Text(mood.label, style = Typo.body(13.5f, FontWeight.Medium), color = Palette.ink)
  }
}

/** Profil'den, paylaşılmış kareye sonradan duygu ve not ekleme (bir kez). */
@Composable
fun CaptionSheet(onDismiss: () -> Unit) {
  val app = LocalApp.current
  val scope = rememberCoroutineScope()
  var mood by remember { mutableStateOf<Mood?>(null) }
  var note by remember { mutableStateOf("") }
  var busy by remember { mutableStateOf(false) }
  UnposedSheet(onDismiss) {
    Column(Modifier.padding(horizontal = 0.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
      Text("Karene bir his ekle.", style = Typo.display(28f), color = Palette.paper)
      Text("Kareni açan herkes görür. Bu kare için bir kez yazılır, sonra değiştirilemez.", style = Typo.body(15f), color = Palette.muted)
      CaptionComposer(mood, { mood = it }, note, { note = it }, onPhoto = false, sidePadding = 0)
      PillButton(
        "Ekle", Modifier.fillMaxWidth(), PillKind.Accent, busy = busy, enabled = (mood != null || note.isNotBlank()) && !com.omegadijital.unposed.core.ContactFilter.containsContact(note),
      ) {
        busy = true
        scope.launch {
          try {
            val n = note.trim()
            app.apply(Api.setCaption(mood, n.ifEmpty { null }))
            onDismiss()
          } catch (e: Throwable) { app.show(AppError.from(e).description) }
          busy = false
        }
      }
    }
  }
}

const val PHOTO_DELETE_MESSAGE =
  "Karen akıştan hemen kalkar. Yeni bir kare paylaşana kadar kimseyi beğenemez ve yeni kimseye yazamazsın; açık sohbetlerin sürer."

/** "Karen silinsin mi?" onayı (Profil ve görüntüleyici ortak). */
@Composable
fun DeletePhotoDialog(onDismiss: () -> Unit, onDeleted: () -> Unit = {}) {
  val app = LocalApp.current
  AlertDialog(
    onDismissRequest = onDismiss,
    containerColor = Palette.surface,
    title = { Text("Karen silinsin mi?", style = Typo.display(22f), color = Palette.paper) },
    text = { Text(PHOTO_DELETE_MESSAGE, style = Typo.body(15f), color = Palette.muted) },
    confirmButton = {
      TextButton({
        onDismiss()
        app.scope.launch {
          try { app.apply(Api.deletePhoto()); onDeleted(); app.show("Karen silindi.") }
          catch (e: Throwable) { app.show(AppError.from(e).description) }
        }
      }) { Text("Kareyi sil", color = Palette.danger, style = Typo.body(15f, FontWeight.SemiBold)) }
    },
    dismissButton = { TextButton(onDismiss) { Text("Vazgeç", color = Palette.paper, style = Typo.body(15f)) } },
  )
}
