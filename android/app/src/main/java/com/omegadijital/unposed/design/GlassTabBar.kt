package com.omegadijital.unposed.design

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Chat
import androidx.compose.material.icons.automirrored.outlined.Chat
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.GridView
import androidx.compose.material.icons.outlined.PersonOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

enum class MainTab { Feed, Reach, Chats, Profile }

/**
 * Yüzen alt bar: Akış, Erişim, ortada kamera, Sohbet, Profil. Kendi bileşenimiz; sistem gezinme çubuğu kullanılmaz.
 * iOS'taki buzlu cam yerine yarı saydam yükseltilmiş zemin ve ince kenar (Android 12+ arka plan bulanıklığı kapsül
 * içinde güvenilir değil).
 */
@Composable
fun GlassTabBar(selection: MainTab, reachBadge: Int, chatBadge: Int, onSelect: (MainTab) -> Unit, onCamera: () -> Unit, modifier: Modifier = Modifier) {
  Row(
    modifier
      .padding(horizontal = 14.dp)
      .fillMaxWidth()
      .height(66.dp)
      .shadow(18.dp, CircleShape, ambientColor = Color.Black, spotColor = Color.Black)
      .clip(CircleShape)
      .background(if (Build.VERSION.SDK_INT >= 31) Color(0xE6262019) else Color(0xF2262019))
      .border(1.dp, Color(0x24FFFFFF), CircleShape),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Item(MainTab.Feed, "Akış", Icons.Outlined.GridView, Icons.Filled.GridView, selection, 0, onSelect)
    Item(MainTab.Reach, "Erişim", Icons.Outlined.FavoriteBorder, Icons.Filled.Favorite, selection, reachBadge, onSelect)
    Box(Modifier.width(70.dp), contentAlignment = Alignment.Center) {
      Box(
        Modifier.size(56.dp).pressable(scaleTo = 0.92f, onClick = onCamera).clip(CircleShape).background(Palette.accent)
          .semantics { contentDescription = "Fotoğraf çek" },
        contentAlignment = Alignment.Center,
      ) { Icon(Icons.Outlined.CameraAlt, null, tint = Palette.accentInk, modifier = Modifier.size(26.dp)) }
    }
    Item(MainTab.Chats, "Sohbet", Icons.AutoMirrored.Outlined.Chat, Icons.AutoMirrored.Filled.Chat, selection, chatBadge, onSelect)
    Item(MainTab.Profile, "Profil", Icons.Outlined.PersonOutline, Icons.Filled.Person, selection, 0, onSelect)
  }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.Item(
  tab: MainTab, title: String, icon: ImageVector, iconOn: ImageVector, selection: MainTab, badge: Int, onSelect: (MainTab) -> Unit,
) {
  val on = selection == tab
  val color = if (on) Palette.paper else Palette.paper.copy(alpha = 0.62f)
  Column(
    Modifier.weight(1f).fillMaxHeight()
      .clickable(role = Role.Tab) { onSelect(tab) }
      .semantics { selected = on; contentDescription = if (badge > 0) "$title, $badge yeni" else title },
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically),
  ) {
    Box(Modifier.height(26.dp), contentAlignment = Alignment.Center) {
      Icon(if (on) iconOn else icon, null, tint = color, modifier = Modifier.size(22.dp))
      if (badge > 0) {
        Box(
          Modifier.align(Alignment.TopEnd).offset(x = 12.dp, y = (-2).dp).widthIn(min = 17.dp).height(17.dp)
            .clip(CircleShape).background(Palette.accent).padding(horizontal = 4.dp),
          contentAlignment = Alignment.Center,
        ) { Text("$badge", style = Typo.body(10.5f, FontWeight.Bold).monospacedDigits(), color = Palette.accentInk) }
      }
    }
    Text(title, style = Typo.body(10.5f, FontWeight.Medium), color = color)
  }
}
