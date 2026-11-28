import SwiftUI

/// Gizli depodaki bir kareyi süreli imzalı adresle yükler. Yükleme sırasında sıcak bir zemin gösterir.
struct RemoteImage: View {
  let path: String
  var placeholder: String? = nil // tam boy yüklenirken küçük boyu göster
  @State private var image: UIImage?
  /// Ekran kaydı sırasında başkalarının kareleri bulanık (#25). Ekran görüntüsü engeli yok (resmi yol yok).
  @State private var captured = UIScreen.main.isCaptured

  var body: some View {
    Rectangle().fill(Palette.raised)
      .overlay {
        if let img = image ?? MediaStore.shared.cachedImage(path) ?? placeholder.flatMap({ MediaStore.shared.cachedImage($0) }) {
          Image(uiImage: img).resizable().scaledToFill()
        }
      }
      .blur(radius: captured && !MediaStore.shared.isOwn(path) ? 28 : 0)
      .clipped()
      .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
        captured = UIScreen.main.isCaptured
      }
      .task(id: path) {
        if let img = MediaStore.shared.cachedImage(path) { image = img; return }
        image = nil
        image = await MediaStore.shared.image(path)
      }
  }
}
