package com.omegadijital.unposed.features.feed

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.omegadijital.unposed.app.AppModel
import com.omegadijital.unposed.core.Api
import com.omegadijital.unposed.core.AppError
import com.omegadijital.unposed.core.FeedItem
import com.omegadijital.unposed.core.MediaStore
import kotlinx.coroutines.launch

class FeedModel {
  val items = mutableStateListOf<FeedItem>()
  var loading by mutableStateOf(false)
  var loaded by mutableStateOf(false)

  suspend fun load(app: AppModel) {
    loading = true
    try {
      val list = Api.feed()
      items.clear(); items.addAll(list)
      MediaStore.prefetchUrls(list.map { it.thumbPath })
      val seen = list.filter { !it.isMine }.map { it.photoId }
      if (seen.isNotEmpty()) app.scope.launch { Api.recordViews(seen, opened = false) }
    } catch (_: Throwable) {
      // Ağ hatasında eski liste kalır.
    }
    loading = false; loaded = true
  }

  suspend fun toggleLike(id: String, app: AppModel) {
    val i = items.indexOfFirst { it.id == id }.takeIf { it >= 0 } ?: return
    if (app.activePhoto == null) {
      app.show("Beğenmek için önce bir kare paylaş.", "Kamera") { app.cameraOpen = true }
      return
    }
    val item = items[i]
    val on = !item.likedByMe
    items[i] = item.copy(likedByMe = on, likeCount = item.likeCount + if (on) 1 else -1)
    try {
      val r = Api.like(id, on)
      items.indexOfFirst { it.id == id }.takeIf { it >= 0 }?.let { j -> items[j] = items[j].copy(likeCount = r.likeCount, likedByMe = r.liked) }
      if (r.matched) {
        for (k in items.indices) if (items[k].userId == item.userId) items[k] = items[k].copy(isMatch = true)
        app.revision += 1
        app.show("${item.displayName} ile eşleştiniz.", "Sohbete başla") { app.openChat(item.userId) }
      }
    } catch (e: Throwable) {
      items.indexOfFirst { it.id == id }.takeIf { it >= 0 }?.let { j ->
        items[j] = items[j].copy(likedByMe = !on, likeCount = items[j].likeCount + if (on) -1 else 1)
      }
      app.show(AppError.from(e).description)
    }
  }

  fun remove(user: String) { items.removeAll { it.userId == user } }

  /** Erişim ekranından açılan (akışta olmayan) kareler de beğenilebilsin diye. */
  fun adopt(extra: List<FeedItem>) {
    for (x in extra) if (items.none { it.id == x.id }) items.add(x)
  }
}
