import SwiftUI

/// "Süre üründür": kalan zaman her yerde canlı. Saniyede bir güncellenir.
enum Clock {
  static func string(_ remaining: TimeInterval) -> String {
    let s = max(0, Int(remaining))
    return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
  }
  static func fraction(until: Date, total: TimeInterval = 86_400, now: Date = .now) -> Double {
    min(1, max(0, until.timeIntervalSince(now) / total))
  }
}

struct Countdown: View {
  let until: Date
  var suffix: String = ""
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { ctx in
      Text(Clock.string(until.timeIntervalSince(ctx.date)) + suffix).monospacedDigit()
    }
  }
}

/// Kalan süre çemberi (prototip .ring)
struct LifeRing: View {
  let until: Date
  var total: TimeInterval = 86_400
  var lineWidth: CGFloat = 4
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { ctx in
      ZStack {
        Circle().stroke(Palette.line, lineWidth: lineWidth)
        Circle().trim(from: 0, to: Clock.fraction(until: until, total: total, now: ctx.date))
          .stroke(Palette.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .animation(.linear(duration: 1), value: ctx.date)
      }
    }
    .accessibilityHidden(true)
  }
}
