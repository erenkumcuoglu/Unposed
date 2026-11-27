import SwiftUI

enum MainTab: Hashable { case feed, reach, chats, profile }

/// Yüzen alt bar: Akış, Erişim, ortada kamera, Sohbet, Profil.
/// iOS 26'da cam efekti (Liquid Glass), iOS 18'de buzlu malzeme. Kendi bileşenimiz; sistem TabView'ı kullanılmaz.
struct GlassTabBar: View {
  @Binding var selection: MainTab
  var reachBadge = 0
  var chatBadge = 0
  let onCamera: () -> Void

  var body: some View {
    HStack(spacing: 0) {
      item(.feed, "Akış", icon: "square.grid.2x2")
      item(.reach, "Erişim", icon: "heart", badge: reachBadge)
      Button(action: onCamera) {
        Image(systemName: "camera").font(.system(size: 24, weight: .semibold))
          .foregroundStyle(Palette.accentInk)
          .frame(width: 56, height: 56)
          .background(Palette.accent, in: Circle())
      }
      .buttonStyle(ShrinkStyle())
      .frame(width: 70)
      .accessibilityLabel("Fotoğraf çek")
      item(.chats, "Sohbet", icon: "bubble.left", badge: chatBadge)
      item(.profile, "Profil", icon: "person")
    }
    .frame(height: 66)
    .modifier(GlassCapsule())
    .padding(.horizontal, 14)
  }

  private func item(_ tab: MainTab, _ title: String, icon: String, badge: Int = 0) -> some View {
    let on = selection == tab
    return Button { selection = tab } label: {
      VStack(spacing: 2) {
        Image(systemName: on ? icon + ".fill" : icon).font(.system(size: 20, weight: on ? .semibold : .regular))
          .frame(height: 26)
          .overlay(alignment: .topTrailing) {
            if badge > 0 {
              Text("\(badge)").font(.system(size: 10.5, weight: .bold)).monospacedDigit()
                .foregroundStyle(Palette.accentInk)
                .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
                .background(Palette.accent, in: Capsule())
                .offset(x: 12, y: -4)
            }
          }
        Text(title).font(.system(size: 10.5, weight: .medium))
      }
      .foregroundStyle(on ? Palette.paper : Palette.paper.opacity(0.62))
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(badge > 0 ? "\(title), \(badge) yeni" : title)
    .accessibilityAddTraits(on ? .isSelected : [])
  }
}

private struct GlassCapsule: ViewModifier {
  func body(content: Content) -> some View {
    if #available(iOS 26.0, *) {
      content
        .glassEffect(.regular.tint(Palette.raised.opacity(0.35)).interactive(), in: Capsule())
        .shadow(color: .black.opacity(0.55), radius: 18, y: 14)
    } else {
      content
        .background(.ultraThinMaterial, in: Capsule())
        .background(Palette.raised.opacity(0.52), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.75), radius: 18, y: 14)
    }
  }
}

struct ShrinkStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.scaleEffect(configuration.isPressed ? 0.92 : 1).animation(Motion.ease, value: configuration.isPressed)
  }
}
