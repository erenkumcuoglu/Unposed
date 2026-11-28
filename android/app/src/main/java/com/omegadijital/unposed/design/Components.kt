package com.omegadijital.unposed.design

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

// Butonlar (prototip .pill)

enum class PillKind { Paper, Accent, Ghost, Danger }

/** Basılınca hafifçe küçülen tıklanabilir alan. */
@Composable
fun Modifier.pressable(enabled: Boolean = true, scaleTo: Float = 0.97f, role: Role = Role.Button, onClick: () -> Unit): Modifier {
  val source = remember { MutableInteractionSource() }
  val pressed by source.collectIsPressedAsState()
  val s by animateFloatAsState(if (pressed) scaleTo else 1f, Motion.ease(300), label = "press")
  return this.scale(s).clickable(source, null, enabled = enabled, role = role, onClick = onClick)
}

@Composable
fun PillButton(
  text: String,
  modifier: Modifier = Modifier,
  kind: PillKind = PillKind.Paper,
  height: Dp = 56.dp,
  enabled: Boolean = true,
  busy: Boolean = false,
  icon: ImageVector? = null,
  onClick: () -> Unit,
) {
  PillContainer(modifier, kind, height, enabled && !busy, onClick) {
    val fg = pillFg(kind)
    if (busy) {
      CircularProgressIndicator(Modifier.size(22.dp), color = fg, strokeWidth = 2.5.dp)
    } else {
      if (icon != null) { Icon(icon, null, tint = fg, modifier = Modifier.size(20.dp)); Spacer(Modifier.width(8.dp)) }
      Text(text, style = Typo.body(16f, FontWeight.SemiBold), color = fg)
    }
  }
}

fun pillFg(kind: PillKind) = when (kind) {
  PillKind.Paper -> Palette.ink; PillKind.Accent -> Palette.accentInk; PillKind.Ghost -> Palette.paper; PillKind.Danger -> Palette.ink
}

fun pillBg(kind: PillKind) = when (kind) {
  PillKind.Paper -> Palette.paper; PillKind.Accent -> Palette.accent; PillKind.Ghost -> Palette.raised; PillKind.Danger -> Palette.danger
}

@Composable
fun PillContainer(
  modifier: Modifier = Modifier, kind: PillKind = PillKind.Paper, height: Dp = 56.dp, enabled: Boolean = true,
  onClick: () -> Unit, content: @Composable RowScope.() -> Unit,
) {
  Row(
    modifier
      .heightIn(min = height)
      .pressable(enabled, onClick = onClick)
      .clip(CircleShape)
      .background(pillBg(kind).copy(alpha = if (enabled) 1f else 0.45f))
      .padding(horizontal = 16.dp),
    horizontalArrangement = Arrangement.Center,
    verticalAlignment = Alignment.CenterVertically,
    content = content,
  )
}

/** Yuvarlak, buzlu küçük düğme (kapat, menü). */
@Composable
fun RoundIconButton(icon: ImageVector, label: String, plain: Boolean = false, modifier: Modifier = Modifier, onClick: () -> Unit) {
  Box(
    modifier
      .size(44.dp)
      .clip(CircleShape)
      .then(if (plain) Modifier else Modifier.background(Palette.raised.copy(alpha = 0.6f)))
      .clickable(role = Role.Button, onClick = onClick)
      .semantics { contentDescription = label },
    contentAlignment = Alignment.Center,
  ) { Icon(icon, null, tint = Palette.paper, modifier = Modifier.size(22.dp)) }
}

// Çip (prototip .chip)

@Composable
fun Chip(
  modifier: Modifier = Modifier, tint: Color = Palette.paper, live: Boolean = false, iconOnly: Boolean = false,
  label: String? = null, onClick: () -> Unit, content: @Composable RowScope.() -> Unit,
) {
  Row(
    modifier
      .height(36.dp)
      .then(if (iconOnly) Modifier.width(38.dp) else Modifier)
      .clip(CircleShape)
      .background(Palette.surface)
      .border(1.dp, if (live) Palette.accent else Palette.line, CircleShape)
      .clickable(role = Role.Button, onClick = onClick)
      .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
      .padding(horizontal = if (iconOnly) 0.dp else 13.dp),
    horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    androidx.compose.runtime.CompositionLocalProvider(
      androidx.compose.material3.LocalContentColor provides if (live) Palette.accent else tint,
      androidx.compose.material3.LocalTextStyle provides Typo.body(13.5f, FontWeight.Medium),
    ) { content() }
  }
}

/** Kredi bakiyesi çipi (akış ve profil başlığında; alt barda kredi sekmesi yok). */
@Composable
fun CreditChip(balance: Int, suffix: String? = null, onClick: () -> Unit) {
  Chip(tint = Palette.accent, label = "Kredi bakiyesi: $balance", onClick = onClick) {
    Icon(Icons.Outlined.AddCircleOutline, null, Modifier.size(17.dp))
    Text("$balance" + (suffix?.let { " $it" } ?: ""), maxLines = 1, style = Typo.body(13.5f, FontWeight.Medium).monospacedDigits())
  }
}

// Form alanları (prototip .field, .seg)

@Composable
fun FieldLabel(title: String, content: @Composable () -> Unit) {
  Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
    Text(title, style = Typo.body(13f), color = Palette.muted)
    content()
  }
}

@Composable
fun UnposedTextField(
  value: String,
  onValueChange: (String) -> Unit,
  placeholder: String,
  modifier: Modifier = Modifier,
  keyboard: KeyboardType = KeyboardType.Text,
  capitalization: KeyboardCapitalization = KeyboardCapitalization.Words,
  imeAction: androidx.compose.ui.text.input.ImeAction = androidx.compose.ui.text.input.ImeAction.Next,
  onIme: () -> Unit = {},
) {
  val shape = RoundedCornerShape(14.dp)
  BasicTextField(
    value = value,
    onValueChange = onValueChange,
    singleLine = true,
    textStyle = Typo.body(17f).copy(color = Palette.paper),
    cursorBrush = SolidColor(Palette.accent),
    keyboardOptions = KeyboardOptions(capitalization = capitalization, autoCorrectEnabled = false, keyboardType = keyboard, imeAction = imeAction),
    keyboardActions = KeyboardActions(onAny = { onIme() }),
    modifier = modifier.fillMaxWidth(),
    decorationBox = { inner ->
      Box(
        Modifier.fillMaxWidth().height(52.dp).clip(shape).background(Palette.surface).border(1.dp, Palette.line, shape)
          .padding(horizontal = 16.dp),
        contentAlignment = Alignment.CenterStart,
      ) {
        if (value.isEmpty()) Text(placeholder, style = Typo.body(17f), color = Palette.placeholder)
        inner()
      }
    },
  )
}

@Composable
fun <T> Segmented(options: List<T>, selection: T?, title: (T) -> String, onSelect: (T) -> Unit) {
  val outer = RoundedCornerShape(12.dp)
  Row(
    Modifier.fillMaxWidth().clip(outer).background(Palette.surface).border(1.dp, Palette.line, outer).padding(2.dp),
    horizontalArrangement = Arrangement.spacedBy(2.dp),
  ) {
    options.forEach { o ->
      val on = o == selection
      Box(
        Modifier.weight(1f).heightIn(min = 40.dp)
          .then(if (on) Modifier.shadow(3.dp, RoundedCornerShape(10.dp)).background(Palette.raised, RoundedCornerShape(10.dp)) else Modifier)
          .clip(RoundedCornerShape(10.dp))
          .clickable(role = Role.RadioButton) { onSelect(o) }
          .semantics { selected = on },
        contentAlignment = Alignment.Center,
      ) {
        Text(title(o), style = Typo.body(14.5f, FontWeight.Medium), color = if (on) Palette.paper else Palette.muted)
      }
    }
  }
}

// Boş durum kartı (prototip .empty)

@Composable
fun EmptyCard(title: String, message: String, modifier: Modifier = Modifier, actions: (@Composable () -> Unit)? = null) {
  Column(
    modifier.fillMaxWidth()
      .drawBehind {
        drawRoundRect(
          Palette.line, cornerRadius = CornerRadius(20.dp.toPx()),
          style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))),
        )
      }
      .padding(vertical = 22.dp, horizontal = 18.dp),
    verticalArrangement = Arrangement.spacedBy(4.dp),
  ) {
    Text(title, style = Typo.display(18f), color = Palette.paper)
    Text(message, style = Typo.body(15f), color = Palette.muted)
    if (actions != null) Box(Modifier.padding(top = 10.dp)) { actions() }
  }
}

/**
 * Amblem "B · Çember" (karar 2026-11-28): kapanmamış halka (kalan süre) ve ucunda nokta (şu an).
 * 100 birimlik kutu: halka r30 · çizgi 13 · yuvarlak uç · saat 12'den saat yönünde 132 birim; nokta (28.8, 28.8) r8.
 * Halka zemine göre paper ya da ink; nokta accent. En küçük boyut 20 dp. Döndürme, halkayı kapatma.
 */
@Composable
fun Emblem(size: Dp = 40.dp, ring: Color = Palette.paper, dot: Color = Palette.accent, modifier: Modifier = Modifier) {
  androidx.compose.foundation.Canvas(modifier.size(size).semantics { }) {
    val k = this.size.width / 100f
    val sweep = (132f / (2f * Math.PI.toFloat() * 30f)) * 360f
    drawArc(
      ring, -90f, sweep, false,
      topLeft = androidx.compose.ui.geometry.Offset(20f * k, 20f * k), size = androidx.compose.ui.geometry.Size(60f * k, 60f * k),
      style = androidx.compose.ui.graphics.drawscope.Stroke(13f * k, cap = androidx.compose.ui.graphics.StrokeCap.Round),
    )
    drawCircle(dot, 8f * k, androidx.compose.ui.geometry.Offset(28.8f * k, 28.8f * k))
  }
}

/** Amblemli logotip (koyu zeminde): amblem + "unposed.". */
@Composable
fun Logo(size: Float = 34f, modifier: Modifier = Modifier) {
  Row(
    modifier.semantics(mergeDescendants = true) { contentDescription = "Unposed" },
    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy((size * 0.22f).dp),
  ) {
    Emblem((size * 1.07f).dp)
    Wordmark(size)
  }
}

/** "unposed." logotipi */
@Composable
fun Wordmark(size: Float = 34f, modifier: Modifier = Modifier) {
  Text(
    buildAnnotatedString {
      append("unposed"); withStyle(SpanStyle(color = Palette.accent)) { append(".") }
    },
    style = Typo.display(size, tracking = -0.04f), color = Palette.paper,
    modifier = modifier.semantics { contentDescription = "Unposed" },
  )
}

/** Bölüm başlığı (prototip: .top h1 30px) */
@Composable
fun SectionHeader(title: String, trailing: (@Composable () -> Unit)? = null) {
  Row(
    Modifier.fillMaxWidth().padding(start = 18.dp, end = 18.dp, top = 8.dp, bottom = 12.dp).defaultMinSize(minHeight = 40.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Text(title, style = Typo.display(30f), color = Palette.paper, modifier = Modifier.weight(1f))
    trailing?.invoke()
  }
}

@Composable
fun Divider(modifier: Modifier = Modifier) {
  Box(modifier.fillMaxWidth().height(1.dp).background(Palette.line))
}

