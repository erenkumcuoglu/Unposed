import SwiftUI
import UIKit

/// Prototipteki (prototype/index.html, alpha 0.2) renk ve tip belirteçleri.
enum Palette {
  static let ink = Color(hex: 0x0E0C0B)        // ana zemin
  static let surface = Color(hex: 0x1A1614)    // alan, kart
  static let raised = Color(hex: 0x26201D)     // yükseltilmiş, ikincil buton
  static let paper = Color(hex: 0xF4EFE8)      // metin, birincil buton
  static let muted = Color(hex: 0xA89E93)      // ikincil metin
  static let line = Color(hex: 0xF4EFE8, opacity: 0.12)
  static let accent = Color(hex: 0xFF5A36)     // turuncu vurgu
  static let accentInk = Color(hex: 0x1B0802)  // vurgu üstündeki metin
  static let accentDeep = Color(hex: 0xB5300F) // paper dolgusu üstündeki eylem metni
  static let ok = Color(hex: 0x9AD68B)
  static let danger = Color(hex: 0xFFB4A3)
  static let placeholder = Color(hex: 0x8D8379)
}

extension Color {
  init(hex: UInt32, opacity: Double = 1) {
    self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255, opacity: opacity)
  }
}

/// Başlıklar Bricolage Grotesque (değişken yazı tipi: opsz 96, wght 800/600), gövde sistem yazı tipi.
enum Typo {
  static func display(_ size: CGFloat, weight: CGFloat = 800) -> Font {
    Font(bricolage(size: size, weight: weight))
  }

  /// Dinamik yazı boyutuyla ölçeklenir.
  static func display(_ size: CGFloat, relativeTo style: UIFont.TextStyle, weight: CGFloat = 800) -> Font {
    Font(UIFontMetrics(forTextStyle: style).scaledFont(for: bricolage(size: size, weight: weight)))
  }

  static func body(_ size: CGFloat = 15, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight)
  }

  private static func bricolage(size: CGFloat, weight: CGFloat) -> UIFont {
    let wght = 0x77676874, opsz = 0x6F70737A // 'wght', 'opsz'
    let desc = UIFontDescriptor(fontAttributes: [
      .family: "Bricolage Grotesque",
      UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: weight, opsz: min(96, max(12, size))],
    ])
    let font = UIFont(descriptor: desc, size: size)
    return font.familyName == "Bricolage Grotesque" ? font : .systemFont(ofSize: size, weight: weight >= 700 ? .heavy : .semibold)
  }
}

enum Motion {
  /// cubic-bezier(.16,1,.3,1) yaklaşığı
  static let ease = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.5)
}

/// Başlıklarda sıkı harf aralığı (prototip: letter-spacing -.03em).
extension View {
  func displayTracking(_ size: CGFloat) -> some View { tracking(-0.03 * size) }
}
