import Foundation
import Observation

@MainActor
@Observable
final class FeedModel {
  var items: [FeedItem] = []
  var loading = false
  var loaded = false

  func load() async {
    loading = true; defer { loading = false; loaded = true }
    do {
      let list = try await API.feed()
      items = list
      await MediaStore.shared.prefetchURLs(list.map(\.thumbPath))
      let seen = list.filter { !$0.isMine }.map(\.photoId)
      if !seen.isEmpty { Task { await API.recordViews(seen, opened: false) } }
    } catch {
      // Ağ hatasında eski liste kalır.
    }
  }

  func toggleLike(_ id: UUID, app: AppModel) async {
    guard let i = items.firstIndex(where: { $0.id == id }) else { return }
    guard app.activePhoto != nil else {
      app.show("Beğenmek için önce bir kare paylaş.", action: "Kamera") { app.cameraOpen = true }
      return
    }
    let on = !items[i].likedByMe
    items[i].likedByMe = on
    items[i].likeCount += on ? 1 : -1
    do {
      let r = try await API.like(id, on: on)
      if let j = items.firstIndex(where: { $0.id == id }) { items[j].likeCount = r.likeCount; items[j].likedByMe = r.liked }
      if r.matched {
        for k in items.indices where items[k].userId == items[i].userId { items[k].isMatch = true }
        let name = items[i].displayName, user = items[i].userId
        app.revision += 1
        app.show("\(name) ile eşleştiniz.", action: "Sohbete başla") { app.openChat(with: user) }
      }
    } catch {
      if let j = items.firstIndex(where: { $0.id == id }) { items[j].likedByMe = !on; items[j].likeCount += on ? -1 : 1 }
      app.show(AppError.from(error).errorDescription)
    }
  }

  func remove(user: UUID) { items.removeAll { $0.userId == user } }

  /// Erişim ekranından açılan (akışta olmayan) kareler de beğenilebilsin diye.
  func adopt(_ extra: [FeedItem]) {
    for x in extra where !items.contains(where: { $0.id == x.id }) { items.append(x) }
  }
}
