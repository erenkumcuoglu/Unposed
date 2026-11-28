import SwiftUI

// MARK: - Butonlar (prototip .pill)

enum PillKind { case paper, accent, ghost, danger }

struct PillButtonStyle: ButtonStyle {
  var kind: PillKind = .paper
  var height: CGFloat = 56
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Typo.body(16, weight: .semibold))
      .frame(maxWidth: .infinity, minHeight: height)
      .foregroundStyle(fg)
      .background(bg, in: Capsule())
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .opacity(enabled ? 1 : 0.45)
      .animation(Motion.ease, value: configuration.isPressed)
      .contentShape(Capsule())
  }

  private var fg: Color {
    switch kind { case .paper: Palette.ink; case .accent: Palette.accentInk; case .ghost: Palette.paper; case .danger: Palette.ink }
  }
  private var bg: Color {
    switch kind { case .paper: Palette.paper; case .accent: Palette.accent; case .ghost: Palette.raised; case .danger: Palette.danger }
  }
}

extension ButtonStyle where Self == PillButtonStyle {
  static func pill(_ kind: PillKind = .paper, height: CGFloat = 56) -> PillButtonStyle { PillButtonStyle(kind: kind, height: height) }
}

/// Yuvarlak, buzlu küçük düğme (kapat, menü).
struct RoundIconButton: View {
  let systemName: String
  let label: String
  var plain = false
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Image(systemName: systemName).font(.system(size: 17, weight: .semibold))
        .frame(width: 44, height: 44)
        .background { if !plain { Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark) } }
    }
    .foregroundStyle(Palette.paper)
    .accessibilityLabel(label)
  }
}

// MARK: - Çip (prototip .chip)

struct Chip<Label: View>: View {
  var tint: Color = Palette.paper
  var live = false
  var iconOnly = false
  let action: () -> Void
  @ViewBuilder let label: () -> Label

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) { label() }
        .font(Typo.body(13.5, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, iconOnly ? 0 : 13)
        .frame(width: iconOnly ? 38 : nil, height: 36)
        .foregroundStyle(live ? Palette.accent : tint)
        .background(Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(live ? Palette.accent : Palette.line, lineWidth: 1))
    }
    .buttonStyle(.plain)
  }
}

/// Kredi bakiyesi çipi (akış ve profil başlığında; alt barda kredi sekmesi yok).
struct CreditChip: View {
  let balance: Int
  var suffix: String? = nil
  let action: () -> Void
  var body: some View {
    Chip(tint: Palette.accent, action: action) {
      Image(systemName: "plus.circle").font(.system(size: 15, weight: .medium))
      Text("\(balance)").monospacedDigit() + Text(suffix.map { " \($0)" } ?? "")
    }
    .accessibilityLabel("Kredi bakiyesi: \(balance)")
  }
}

// MARK: - Form alanları (prototip .field, .seg)

struct FieldLabel<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(Typo.body(13)).foregroundStyle(Palette.muted)
      content()
    }
  }
}

struct UnposedTextField: View {
  let placeholder: String
  @Binding var text: String
  var keyboard: UIKeyboardType = .default
  var capitalization: TextInputAutocapitalization = .words
  var body: some View {
    TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Palette.placeholder))
      .font(Typo.body(17))
      .keyboardType(keyboard)
      .textInputAutocapitalization(capitalization)
      .autocorrectionDisabled()
      .tint(Palette.accent)
      .padding(.horizontal, 16)
      .frame(height: 52)
      .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.line))
  }
}

struct Segmented<T: Hashable>: View {
  let options: [T]
  @Binding var selection: T?
  let title: (T) -> String
  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.self) { o in
        let on = o == selection
        Button { withAnimation(.easeOut(duration: 0.25)) { selection = o } } label: {
          Text(title(o)).font(Typo.body(14.5, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 40)
            .foregroundStyle(on ? Palette.paper : Palette.muted)
            .background { if on { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.raised).shadow(color: .black, radius: 3, y: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
      }
    }
    .padding(2)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.line))
  }
}

// MARK: - Boş durum kartı (prototip .empty)

struct EmptyCard<Actions: View>: View {
  let title: String
  let message: String
  @ViewBuilder var actions: () -> Actions
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(Typo.display(18)).foregroundStyle(Palette.paper)
      Text(message).font(Typo.body(15)).foregroundStyle(Palette.muted)
      actions().padding(.top, 10)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, 22).padding(.horizontal, 18)
    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
  }
}

extension EmptyCard where Actions == EmptyView {
  init(title: String, message: String) { self.init(title: title, message: message) { EmptyView() } }
}

/// "unposed." logotipi
/// Amblem "B · Çember" (marka rehberi, karar 2026-11-28): kapanmamış halka (kalan süre) ve ucunda nokta (şu an).
/// Ölçüler rehberle birebir: 100 birimlik kutu, halka r30 · çizgi 13 · yuvarlak uç · saat 12'den 132 birim; nokta (28.8, 28.8) r8.
/// Halka zemine göre paper ya da ink; nokta accent (yalnız accent zeminde paper). En küçük boyut 20 pt. Döndürme, halkayı kapatma.
struct Emblem: View {
  var size: CGFloat = 40
  var ring: Color = Palette.paper
  var dot: Color = Palette.accent
  var body: some View {
    Canvas { ctx, s in
      let k = s.width / 100
      let r = 30 * k, sweep = 132 / (2 * Double.pi * 30) * 360
      var arc = Path()
      arc.addArc(center: CGPoint(x: 50 * k, y: 50 * k), radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + sweep), clockwise: false)
      ctx.stroke(arc, with: .color(ring), style: StrokeStyle(lineWidth: 13 * k, lineCap: .round))
      ctx.fill(Path(ellipseIn: CGRect(x: (28.8 - 8) * k, y: (28.8 - 8) * k, width: 16 * k, height: 16 * k)), with: .color(dot))
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// Amblemli logotip (koyu zeminde): amblem + "unposed.".
struct Logo: View {
  var size: CGFloat = 34
  var body: some View {
    HStack(spacing: size * 0.22) {
      Emblem(size: size * 1.07)
      Wordmark(size: size)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Unposed")
  }
}

struct Wordmark: View {
  var size: CGFloat = 34
  var body: some View {
    (Text("unposed") + Text(".").foregroundColor(Palette.accent))
      .font(Typo.display(size)).tracking(-0.04 * size)
      .foregroundStyle(Palette.paper)
      .accessibilityLabel("Unposed")
  }
}

// MARK: - Bildirim balonu (prototip .toast)

struct Toast: Equatable, Identifiable {
  let id = UUID()
  let message: String
  var actionTitle: String? = nil
  var action: (() -> Void)? = nil
  static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

struct ToastView: View {
  let toast: Toast
  let dismiss: () -> Void
  var body: some View {
    HStack(spacing: 10) {
      Text(toast.message).font(Typo.body(14, weight: .medium))
      Spacer(minLength: 0)
      if let title = toast.actionTitle {
        Button(title) { dismiss(); toast.action?() }
          .font(Typo.body(14, weight: .bold)).foregroundStyle(Palette.accentDeep)
      }
    }
    .foregroundStyle(Palette.ink)
    .padding(.horizontal, 16).padding(.vertical, 13)
    .background(Palette.paper, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .shadow(color: .black.opacity(0.6), radius: 15, y: 16)
    .padding(.horizontal, 16)
  }
}

/// Bildirim balonunu gösterir. Tam ekran kaplamalar (kamera, görüntüleyici) kökün üstünde durduğu için
/// her kaplama da kendi kabını taşır.
struct ToastHost: ViewModifier {
  @Environment(AppModel.self) private var model
  func body(content: Content) -> some View {
    content.overlay(alignment: .top) {
      if let t = model.toast {
        ToastView(toast: t) { model.toast = nil }
          .padding(.top, 8)
          .transition(.move(edge: .top).combined(with: .opacity))
          .task(id: t.id) {
            try? await Task.sleep(for: .seconds(3.6))
            if model.toast == t { model.toast = nil }
          }
      }
    }
    .animation(Motion.ease, value: model.toast)
  }
}

extension View {
  func toastHost() -> some View { modifier(ToastHost()) }
}
