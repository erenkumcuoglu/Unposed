import UIKit

/// Çekimden sonra cihazda: 3:4 kırpma, iki boy (1080×1440 ve 360×480 JPEG, kalite 0,7), meta veri temizliği
/// (yeniden çizim EXIF ve konum bilgisini taşımaz) ve boş/karanlık kare kontrolü.
/// Müstehcenlik modeli ayrı iş: #10.
enum FramePipeline {
  struct Output {
    let full: Data
    let thumb: Data
    let preview: UIImage
    let check: [String: Double]
  }

  enum Rejection: Error { case tooDark, blank }

  static func process(_ image: UIImage) throws -> Output {
    let fullImg = render(image, size: CGSize(width: 1080, height: 1440))
    let thumbImg = render(image, size: CGSize(width: 360, height: 480))
    let stats = luminance(of: thumbImg)
    // Eşikler ilk tahmindir; gerçek karelerle ayarlanmalı (tahlil §2.5).
    if stats.mean < 0.06 { throw Rejection.tooDark }
    if stats.deviation < 0.025 { throw Rejection.blank }
    guard let full = fullImg.jpegData(compressionQuality: 0.7), let thumb = thumbImg.jpegData(compressionQuality: 0.7) else {
      throw Rejection.blank
    }
    return Output(full: full, thumb: thumb, preview: fullImg,
                  check: ["mean_luma": round(stats.mean * 1000) / 1000, "luma_sd": round(stats.deviation * 1000) / 1000])
  }

  /// Ortayı 3:4 kırparak hedef boya çizer.
  private static func render(_ image: UIImage, size: CGSize) -> UIImage {
    let fmt = UIGraphicsImageRendererFormat()
    fmt.scale = 1
    fmt.opaque = true
    return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
      let s = image.size
      let scale = max(size.width / s.width, size.height / s.height)
      let w = s.width * scale, h = s.height * scale
      image.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
    }
  }

  private static func luminance(of image: UIImage) -> (mean: Double, deviation: Double) {
    let n = 32
    var px = [UInt8](repeating: 0, count: n * n * 4)
    guard let cg = image.cgImage,
          let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return (1, 1) }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
    var values = [Double]()
    values.reserveCapacity(n * n)
    for i in stride(from: 0, to: px.count, by: 4) {
      values.append((0.2126 * Double(px[i]) + 0.7152 * Double(px[i + 1]) + 0.0722 * Double(px[i + 2])) / 255)
    }
    let mean = values.reduce(0, +) / Double(values.count)
    let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
    return (mean, variance.squareRoot())
  }
}

#if targetEnvironment(simulator)
/// Simülatörde kamera yok: açıkça işaretli bir örnek kare üretir. Yalnızca simülatör derlemesinde vardır.
enum SimulatorSampleFrame {
  static func make(seed: Int) -> UIImage {
    let size = CGSize(width: 1080, height: 1440)
    let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
    return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
      let hue = CGFloat(seed % 12) / 12
      let colors = [UIColor(hue: hue, saturation: 0.5, brightness: 0.7, alpha: 1).cgColor,
                    UIColor(hue: hue + 0.08, saturation: 0.7, brightness: 0.2, alpha: 1).cgColor] as CFArray
      let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
      ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
      for k in 0..<6 {
        let r = CGFloat(140 + (seed * 53 + k * 97) % 240)
        let x = CGFloat((seed * 131 + k * 211) % 1080), y = CGFloat((seed * 71 + k * 173) % 1440)
        UIColor(white: 1, alpha: 0.12).setFill()
        UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
      }
      // Önizleme tam ekranda kenarlardan kırpıldığı için yazılar ortada ve dar tutulur.
      let a1: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 64, weight: .heavy), .foregroundColor: UIColor.white]
      let a2: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 32, weight: .medium), .foregroundColor: UIColor.white.withAlphaComponent(0.8)]
      var y = size.height * 0.40
      for (line, attrs) in [("SİMÜLATÖR", a1), ("ÖRNEK KARESİ", a1), ("Gerçek kamera değil", a2), ("yalnızca geliştirme", a2)] {
        let str = line as NSString, sz = str.size(withAttributes: attrs)
        str.draw(at: CGPoint(x: (size.width - sz.width) / 2, y: y), withAttributes: attrs)
        y += sz.height + 6
      }
    }
  }
}
#endif
