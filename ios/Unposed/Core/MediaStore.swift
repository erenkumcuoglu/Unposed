import Supabase
import UIKit

/// Kareler gizli depoda; herkese açık adres yok. Süreli imzalı adresler toplu alınır ve süresi boyunca yeniden kullanılır
/// (imzalı adresler CDN'de token başına önbelleklenir). Görseller yola göre bellekte tutulur.
@MainActor
final class MediaStore {
  static let shared = MediaStore()
  private let ttl = 600 // saniye
  private var urls: [String: (url: URL, until: Date)] = [:]
  private let images = NSCache<NSString, UIImage>()
  private var inflight: [String: Task<UIImage?, Never>] = [:]
  /// Oturumdaki kullanıcının klasörü ("{uid}/"): kendi kareleri ekran kaydında bulanıklaşmaz.
  var ownerPrefix: String?
  func isOwn(_ path: String) -> Bool { ownerPrefix.map { path.hasPrefix($0) } ?? false }

  func cachedImage(_ path: String) -> UIImage? { images.object(forKey: path as NSString) }

  /// Akış açılırken küçük görsellerin adreslerini tek istekte alır.
  func prefetchURLs(_ paths: [String]) async {
    let now = Date()
    let missing = Array(Set(paths.filter { (urls[$0]?.until ?? .distantPast) <= now }))
    guard !missing.isEmpty else { return }
    guard let results = try? await Backend.client.storage.from("photos").createSignedURLs(paths: missing, expiresIn: ttl) else { return }
    let until = now.addingTimeInterval(TimeInterval(ttl - 60))
    for r in results { if case let .success(path, url) = r { urls[path] = (url, until) } }
  }

  func image(_ path: String) async -> UIImage? {
    if let img = cachedImage(path) { return img }
    if let t = inflight[path] { return await t.value }
    let task = Task<UIImage?, Never> { [weak self] in
      guard let self else { return nil }
      await self.prefetchURLs([path])
      guard let url = self.urls[path]?.url,
            let (data, resp) = try? await URLSession.shared.data(from: url),
            (resp as? HTTPURLResponse)?.statusCode == 200,
            let img = UIImage(data: data) else { return nil }
      self.images.setObject(img, forKey: path as NSString)
      return img
    }
    inflight[path] = task
    let img = await task.value
    inflight[path] = nil
    return img
  }

  /// Az önce çekilen kareyi yeniden indirmemek için.
  func store(_ image: UIImage, for path: String) { images.setObject(image, forKey: path as NSString) }
}
