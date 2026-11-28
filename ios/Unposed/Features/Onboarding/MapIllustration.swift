import SwiftUI

/// Konum ekranının arka planı: sade bir şehir haritası çizimi (gerçek harita değil). Yalnızca tasarım sistemi tokenları:
/// zemin ink, su surface, park raised, sokaklar line. Ortada markanın motifi: süre halkası (LifeRing) ve
/// "şu an" noktası (amblemdeki accent nokta). Halka yaklaşık konumu anlatır: tam konum değil, şehrin.
struct MapIllustration: View {
  @Environment(\.accessibilityReduceMotion) private var reduce

  var body: some View {
    GeometryReader { g in
      let size = g.size
      let pin = CGPoint(x: size.width * 0.52, y: size.height * 0.34)
      ZStack {
        Canvas { ctx, s in draw(ctx, s) }
        TimelineView(.animation(paused: reduce)) { t in
          let phase = reduce ? 0.4 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
          ZStack {
            // LifeRing motifi: line izi, accent yay, yuvarlak uç, saat 12'den
            Circle().stroke(Palette.line, lineWidth: 4).frame(width: 220, height: 220)
            Circle().trim(from: 0, to: 0.7)
              .stroke(Palette.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
              .rotationEffect(.degrees(-90)).frame(width: 220, height: 220)
            // "şu an" noktası ve yayılan halka
            Circle().stroke(Palette.accent.opacity(0.5 * (1 - phase)), lineWidth: 2)
              .frame(width: 22 + 90 * phase, height: 22 + 90 * phase)
            Circle().fill(Palette.accent).frame(width: 22, height: 22)
          }
          .position(pin)
        }
      }
      .overlay {
        // Alttaki pencereye doğru kararır.
        LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: Palette.ink.opacity(0.95), location: 0.8)],
                       startPoint: .top, endPoint: .bottom)
      }
    }
    .background(Palette.ink)
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }

  private func draw(_ ctx: GraphicsContext, _ s: CGSize) {
    let w = s.width, h = s.height
    // Su: kıvrımlı bir boğaz şeridi
    var water = Path()
    water.move(to: CGPoint(x: w * 0.70, y: -10))
    water.addCurve(to: CGPoint(x: w * 0.78, y: h * 0.45), control1: CGPoint(x: w * 0.62, y: h * 0.15), control2: CGPoint(x: w * 0.90, y: h * 0.30))
    water.addCurve(to: CGPoint(x: w * 0.62, y: h + 10), control1: CGPoint(x: w * 0.66, y: h * 0.60), control2: CGPoint(x: w * 0.70, y: h * 0.85))
    water.addLine(to: CGPoint(x: w * 0.92, y: h + 10))
    water.addCurve(to: CGPoint(x: w * 0.98, y: h * 0.45), control1: CGPoint(x: w * 0.95, y: h * 0.80), control2: CGPoint(x: w * 0.86, y: h * 0.60))
    water.addCurve(to: CGPoint(x: w * 0.86, y: -10), control1: CGPoint(x: w * 1.08, y: h * 0.30), control2: CGPoint(x: w * 0.80, y: h * 0.12))
    water.closeSubpath()
    ctx.fill(water, with: .color(Palette.surface))

    // Parklar
    for (x, y, r) in [(0.18, 0.22, 46.0), (0.38, 0.62, 34.0), (0.55, 0.10, 26.0)] {
      ctx.fill(Path(ellipseIn: CGRect(x: w * x - r, y: h * y - r * 0.7, width: r * 2, height: r * 1.4)),
               with: .color(Palette.raised))
    }

    // Ara sokaklar: hafif eğik bir ızgara
    var minor = Path()
    var rng = SeededRandom(seed: 7)
    for i in 0..<14 {
      let y = h * Double(i) / 13 + rng.next(-10, 10)
      minor.move(to: CGPoint(x: -20, y: y)); minor.addLine(to: CGPoint(x: w + 20, y: y + rng.next(-30, 30)))
    }
    for i in 0..<9 {
      let x = w * Double(i) / 8 + rng.next(-12, 12)
      minor.move(to: CGPoint(x: x, y: -20)); minor.addLine(to: CGPoint(x: x + rng.next(-40, 40), y: h + 20))
    }
    ctx.stroke(minor, with: .color(Palette.line.opacity(0.5)), lineWidth: 1)

    // Ana yollar
    var major = Path()
    major.move(to: CGPoint(x: -20, y: h * 0.40))
    major.addCurve(to: CGPoint(x: w * 0.72, y: h * 0.30), control1: CGPoint(x: w * 0.25, y: h * 0.30), control2: CGPoint(x: w * 0.45, y: h * 0.42))
    major.move(to: CGPoint(x: w * 0.30, y: -20))
    major.addCurve(to: CGPoint(x: w * 0.45, y: h + 20), control1: CGPoint(x: w * 0.40, y: h * 0.35), control2: CGPoint(x: w * 0.20, y: h * 0.70))
    major.move(to: CGPoint(x: w * 0.66, y: h * 0.52))
    major.addLine(to: CGPoint(x: w * 0.98, y: h * 0.48)) // köprü
    ctx.stroke(major, with: .color(Palette.line), lineWidth: 3)
  }
}

/// Çizimin her açılışta aynı görünmesi için sabit tohumlu rastgele sayı.
private struct SeededRandom {
  private var state: UInt64
  init(seed: UInt64) { state = seed }
  mutating func next(_ lo: Double, _ hi: Double) -> Double {
    state = state &* 6364136223846793005 &+ 1442695040888963407
    return lo + (hi - lo) * Double(state >> 11) / Double(1 << 53)
  }
}
