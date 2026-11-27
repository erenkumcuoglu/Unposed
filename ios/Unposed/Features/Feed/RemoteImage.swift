import SwiftUI

/// Gizli depodaki bir kareyi süreli imzalı adresle yükler. Yükleme sırasında sıcak bir zemin gösterir.
struct RemoteImage: View {
  let path: String
  var placeholder: String? = nil // tam boy yüklenirken küçük boyu göster
  @State private var image: UIImage?

  var body: some View {
    Rectangle().fill(Palette.raised)
      .overlay {
        if let img = image ?? MediaStore.shared.cachedImage(path) ?? placeholder.flatMap({ MediaStore.shared.cachedImage($0) }) {
          Image(uiImage: img).resizable().scaledToFill()
        }
      }
      .clipped()
      .task(id: path) {
        if let img = MediaStore.shared.cachedImage(path) { image = img; return }
        image = nil
        image = await MediaStore.shared.image(path)
      }
  }
}
