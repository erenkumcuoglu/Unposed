import SwiftUI

/// Ödeme duvarının açıldığı bağlam: fayda başına bir sayfa, ilgili sayfada açılır (#19).
enum PaywallContext: String, Identifiable {
  /// "Kredi al": sayfalar kendiliğinden döner.
  case general
  case message, boost, life, filter, city, first
  var id: String { rawValue }
  static let slides: [PaywallContext] = [.message, .boost, .life, .filter, .city, .first]
}

/// Ödeme duvarı (prototip #pay): fayda anlatımı, paketler, satın al. Bedeller ve paketler app_config'ten.
struct PaywallView: View {
  @Environment(AppModel.self) private var app
  let context: PaywallContext
  @State private var page = 0
  @State private var selected: String?
  @State private var busy = false
  @State private var autoplay = true

  private var cfg: RemoteConfig { app.config }
  private var packs: [CreditPack] { cfg.packs }
  private var pack: CreditPack? { packs.first { $0.id == selected } ?? packs.first { $0.featured } ?? packs.first }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        HStack(spacing: 6) {
          Image(systemName: "plus.circle").font(.system(size: 15, weight: .medium))
          Text("\(app.state?.balance ?? 0)").monospacedDigit() + Text(" kredin var")
        }
        .font(Typo.body(13.5, weight: .medium)).foregroundStyle(Palette.accent)
        .padding(.horizontal, 13).frame(height: 36)
        .background(Palette.surface, in: Capsule()).overlay(Capsule().strokeBorder(Palette.line))
        Spacer()
        RoundIconButton(systemName: "xmark", label: "Kapat") { close() }
      }
      .padding(.horizontal, 18).padding(.top, 8)

      PaywallIllustration(context: PaywallContext.slides[page])
        .frame(height: 260).frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { autoplay = false; next() }
        .id(page)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
        .padding(.top, 12)

      VStack(alignment: .leading, spacing: 8) {
        Text(copy.title).font(Typo.display(40)).displayTracking(40).foregroundStyle(Palette.paper)
          .fixedSize(horizontal: false, vertical: true)
        Text(copy.body).font(Typo.body(16)).foregroundStyle(Palette.muted)
        HStack(spacing: 6) {
          ForEach(PaywallContext.slides.indices, id: \.self) { i in
            Capsule().fill(i == page ? Palette.paper : Palette.line).frame(width: i == page ? 18 : 6, height: 6)
          }
        }
        .padding(.top, 6).accessibilityHidden(true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 22)
      .animation(Motion.ease, value: page)

      Spacer(minLength: 12)

      HStack(spacing: 8) {
        ForEach(packs) { p in
          let on = p.id == pack?.id
          Button { selected = p.id } label: {
            VStack(spacing: 2) {
              Text("\(p.credits)").font(Typo.display(30)).monospacedDigit()
              Text("kredi").font(Typo.body(12.5)).foregroundStyle(Palette.muted)
              Text(price(p)).font(Typo.body(14, weight: .semibold)).padding(.top, 6)
            }
            .foregroundStyle(Palette.paper)
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Palette.accent : Palette.line, lineWidth: on ? 2 : 1))
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(on ? .isSelected : [])
        }
      }
      .padding(.horizontal, 18)

      Button { Task { await buy() } } label: {
        if busy { ProgressView().tint(Palette.accentInk) } else { Text(pack.map { "\($0.credits) kredi al" } ?? "Paket yok") }
      }
      .buttonStyle(.pill(.accent)).disabled(busy || pack == nil)
      .padding(.horizontal, 18).padding(.top, 12)

      Button {
        withAnimation(Motion.ease) { app.paywall = nil }
        app.inviteOpen = true
      } label: {
        (Text("Ya da arkadaşını getir: ") + Text("+\(cfg.int("referral_reward_referrer") ?? 15) kredi").foregroundStyle(Palette.accent))
          .font(Typo.body(14, weight: .semibold)).foregroundStyle(Palette.paper)
      }
      .frame(minHeight: 40).padding(.top, 6)
      Text(fine).font(Typo.body(12.5)).foregroundStyle(Palette.muted).tint(Palette.paper).multilineTextAlignment(.center)
        .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 8)
    }
    .background(Palette.ink.ignoresSafeArea())
    .onAppear {
      page = PaywallContext.slides.firstIndex(of: context) ?? 0; autoplay = context == .general
      Telemetry.paywallViewed(context.rawValue)
    }
    .task { await Store.shared.load(cfg.packs.map(\.productId)) }
    .task(id: autoplay) {
      while autoplay {
        try? await Task.sleep(for: .seconds(3.2))
        if autoplay { next() }
      }
    }
  }

  /// Ön bilgilendirme (mesafeli satış): metin app_config.purchase_notice'ten, kesin hali avukattan gelecek.
  private var fine: AttributedString {
    let notice = cfg.string("purchase_notice")
      ?? "Krediler satın alındığı anda hesabına eklenen dijital içeriktir; cayma hakkı yoktur."
    let dev = devFallback ? " Yerel deneme: fiyatlar örnek, ödeme alınmaz." : ""
    let md = "Tek seferlik. Kredilerin süresi dolmaz.\(dev) \(notice) [Kullanım Şartları](\(AppInfo.terms.absoluteString))"
    var a = (try? AttributedString(markdown: md)) ?? AttributedString(md)
    for run in a.runs where run.link != nil { a[run.range].underlineStyle = .single }
    return a
  }

  /// Fiyat mağazadan (yerelleştirilmiş). Mağaza bağlı değilken yalnız hata ayıklamada örnek fiyat gösterilir.
  private func price(_ p: CreditPack) -> String {
    if let product = Store.shared.products[p.id] { return product.localizedPriceString }
    #if DEBUG
    return p.examplePrice ?? "—"
    #else
    return "—"
    #endif
  }

  private var devFallback: Bool {
    #if DEBUG
    return cfg.devPurchases && Store.shared.products.isEmpty
    #else
    return false
    #endif
  }

  private func next() { withAnimation(Motion.ease) { page = (page + 1) % PaywallContext.slides.count } }

  private func close() { withAnimation(Motion.ease) { app.paywall = nil } }

  private var copy: (title: String, body: String) {
    let m = cfg.cost("boost_minutes")
    switch PaywallContext.slides[page] {
    case .message:
      return ("Sohbet yarıda\nkalmasın.", "Günlük \(cfg.cost("free_messages_per_day")) mesajdan sonra \(cfg.cost("cost_message")) kredi, 1 mesaj.")
    case .boost:
      return (m == 60 ? "Bir saat\nen tepede." : "\(m) dakika\nen tepede.", "Karen akışın ilk sırasına çıkar.")
    case .life:
      return ("Güzel kare\nbiraz daha kalsın.", "Karenin ömrüne \(cfg.cost("life_extend_hours")) saat ekle.")
    case .filter:
      return ("Akışı\nsen seç.", "Kimleri göreceğini \(cfg.cost("filter_hours")) saat boyunca filtrele.")
    case .city:
      return ("Başka şehre\ngöz at.", "Günde bir değişiklik ücretsiz, sonrası \(cfg.cost("cost_city_change")) kredi.")
    case .first, .general:
      return ("İlk adımı\nsen at.", "Eşleşmeyi beklemeden tek mesaj gönder.")
    }
  }

  private func buy() async {
    guard let pack else { return }
    busy = true; defer { busy = false }
    Telemetry.purchaseStarted(pack.productId, placement: context.rawValue)
    #if DEBUG
    // Yerel deneme: mağaza bağlanmadan, ödeme alınmadan (sunucuda dev_purchases yalnızca yerelde açık). Yayın derlemesinde yok.
    if cfg.devPurchases && Store.shared.products[pack.id] == nil {
      do {
        let r = try await API.devPurchase(pack.productId)
        Telemetry.purchaseCompleted(pack.productId, price: 0, currency: "TRY")
        app.apply(r.state)
        withAnimation(Motion.ease) { app.paywall = nil; app.celebration = r.credits }
      } catch { app.show(AppError.from(error).errorDescription) }
      return
    }
    #endif
    guard Store.shared.isConfigured, Store.shared.products[pack.id] != nil else {
      app.show("Kredi satışı şu an kapalı. Biraz sonra yeniden dene.")
      return
    }
    let before = app.state?.balance ?? 0
    do {
      guard try await Store.shared.buy(pack.id) else { return } // vazgeçti
      if let p = Store.shared.products[pack.id] {
        Telemetry.purchaseCompleted(pack.productId, price: NSDecimalNumber(decimal: p.price).doubleValue, currency: p.currencyCode ?? "")
        AdMeasurement.shared.purchased(price: NSDecimalNumber(decimal: p.price).doubleValue, currency: p.currencyCode ?? "")
      }
      // Kredi sunucuda, RevenueCat'in web kancasıyla yazılır; birkaç saniye içinde bakiyeye yansır.
      for _ in 0..<12 {
        if let s = try? await API.myState(), s.balance > before {
          app.apply(s)
          withAnimation(Motion.ease) { app.paywall = nil; app.celebration = s.balance - before }
          return
        }
        try? await Task.sleep(for: .seconds(1))
      }
      withAnimation(Motion.ease) { app.paywall = nil }
      app.show("Ödemen alındı. Krediler birkaç dakika içinde hesabında olur.")
    } catch {
      app.show((error as? LocalizedError)?.errorDescription ?? "Satın alma tamamlanamadı. Yeniden dene.")
    }
  }

}

/// Fayda çizimleri (prototip .ill): kendi karen varsa onu kullanır.
private struct PaywallIllustration: View {
  @Environment(AppModel.self) private var app
  let context: PaywallContext

  var body: some View {
    ZStack {
      switch context {
      case .message:
        bubble("Yarın Moda'da mısın?", out: false).offset(x: -60, y: -70)
        bubble("Evet, sen de gel", out: true).offset(x: 50, y: -5)
        bubble("Kaçta?", out: false).offset(x: -80, y: 60)
        coin(Text("\(app.config.cost("cost_message"))")).offset(x: 110, y: 70)
      case .boost:
        ForEach(0..<4, id: \.self) { i in
          tile(width: 74, height: 98).opacity(0.35)
            .offset(x: [-100, 100, -100, 100][i], y: [-60, -60, 60, 60][i])
        }
        tile(width: 130, height: 172, own: true).rotationEffect(.degrees(-4))
          .overlay(alignment: .topLeading) { tag.padding(8) }
      case .life:
        ZStack {
          Circle().stroke(Palette.line, lineWidth: 6)
          Circle().trim(from: 0, to: 0.8).stroke(Palette.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
          tile(width: 160, height: 160, own: true).clipShape(Circle()).padding(18)
        }
        .frame(width: 210, height: 210)
        coin(Text("+\(app.config.cost("life_extend_hours")) sa").font(Typo.display(17))).frame(width: 84).offset(x: 100, y: -90)
      case .filter:
        chip("Herkes", on: false).rotationEffect(.degrees(-5)).offset(x: -70, y: -70)
        chip("Kadınlar", on: true).rotationEffect(.degrees(3)).offset(x: 0, y: 0)
        chip("Erkekler", on: false).rotationEffect(.degrees(-2)).offset(x: -40, y: 75)
        coin(Image(systemName: "line.3.horizontal.decrease")).offset(x: 110, y: -80)
      case .city:
        chip("İzmir", on: false).rotationEffect(.degrees(-6)).offset(x: -90, y: -70)
        chip("Ankara", on: true).rotationEffect(.degrees(3)).offset(x: -10, y: 0)
        chip("Eskişehir", on: false).rotationEffect(.degrees(-3)).offset(x: 60, y: 80)
        coin(Image(systemName: "mappin")).offset(x: 110, y: -85)
      case .first, .general:
        tile(width: 150, height: 200).rotationEffect(.degrees(-5)).offset(x: -50, y: -10)
        bubble("Selam, karen çok iyi", out: true).font(Typo.body(17)).offset(x: 60, y: 80)
      }
    }
    .accessibilityHidden(true)
  }

  private func bubble(_ text: String, out: Bool) -> some View {
    Text(text).font(Typo.body(15)).padding(.horizontal, 14).padding(.vertical, 10)
      .foregroundStyle(out ? Palette.accentInk : Palette.paper)
      .background(out ? Palette.accent : Palette.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }

  private func coin(_ content: some View) -> some View {
    content.font(Typo.display(22)).foregroundStyle(Palette.accentInk)
      .frame(minWidth: 56, minHeight: 56).background(Circle().fill(Palette.accent).frame(minWidth: 56, minHeight: 56))
  }

  private func chip(_ text: String, on: Bool) -> some View {
    Text(text).font(Typo.body(on ? 19 : 15, weight: .semibold))
      .padding(.horizontal, on ? 24 : 16).padding(.vertical, on ? 14 : 10)
      .foregroundStyle(on ? Palette.accentInk : Palette.paper)
      .background(on ? Palette.accent : Palette.surface, in: Capsule())
      .overlay(Capsule().strokeBorder(on ? .clear : Palette.line))
  }

  private var tag: some View {
    Text("Öne çıkarıldı").font(Typo.body(11, weight: .semibold)).foregroundStyle(Palette.accentInk)
      .padding(.horizontal, 7).padding(.vertical, 3).background(Palette.accent, in: Capsule())
  }

  @ViewBuilder private func tile(width: CGFloat, height: CGFloat, own: Bool = false) -> some View {
    Group {
      if own, let p = app.activePhoto { RemoteImage(path: p.thumbPath) } else {
        LinearGradient(colors: [Color(hex: 0x5A4034), Color(hex: 0x1F1815)], startPoint: .topLeading, endPoint: .bottomTrailing)
      }
    }
    .frame(width: width, height: height)
    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
  }
}

/// Satın alma sonrası kutlama (prototip #party): konfeti ve yeni bakiye.
struct CelebrationView: View {
  @Environment(AppModel.self) private var app
  let credits: Int
  @State private var start = Date()

  var body: some View {
    ZStack {
      Palette.ink.ignoresSafeArea()
      Confetti(start: start).ignoresSafeArea().allowsHitTesting(false)
      VStack(spacing: 8) {
        Spacer()
        Text("+\(credits)").font(Typo.display(120)).displayTracking(120).foregroundStyle(Palette.accent).monospacedDigit()
        Text("kredi hesabında.").font(Typo.display(30)).displayTracking(30).foregroundStyle(Palette.paper)
        Text("Bakiyen \(app.state?.balance ?? 0) kredi. Süresi dolmaz.").font(Typo.body(16)).foregroundStyle(Palette.muted)
        Spacer()
        Button("Devam") { withAnimation(Motion.ease) { app.celebration = nil } }
          .buttonStyle(.pill(.accent)).padding(.horizontal, 18).padding(.bottom, 12)
      }
    }
    .sensoryFeedback(.success, trigger: credits)
  }
}

private struct Confetti: View {
  let start: Date
  private struct Piece { let x, delay, dur, drift, spin: Double; let color: Color; let round: Bool }
  private let pieces: [Piece] = (0..<90).map { _ in
    Piece(x: .random(in: 0...1), delay: .random(in: 0...0.7), dur: .random(in: 1.8...3.6), drift: .random(in: -80...80),
          spin: .random(in: -700...700),
          color: [0xFF5A36, 0xF4EFE8, 0xFFC94D, 0x9AD68B, 0x7FB7FF].map { Color(hex: $0) }.randomElement()!,
          round: .random(in: 0...1) > 0.6)
  }
  @Environment(\.accessibilityReduceMotion) private var reduce

  var body: some View {
    if reduce { Color.clear } else {
      TimelineView(.animation) { ctx in
        Canvas { g, size in
          let t = ctx.date.timeIntervalSince(start)
          for p in pieces {
            let k = (t - p.delay) / p.dur
            guard k > 0, k < 1 else { continue }
            let pt = CGPoint(x: p.x * size.width + p.drift * k, y: -20 + (size.height + 40) * k)
            var c = g
            c.translateBy(x: pt.x, y: pt.y)
            c.rotate(by: .degrees(p.spin * k))
            let r = CGRect(x: -4, y: -6, width: 8, height: p.round ? 8 : 12)
            c.fill(p.round ? Path(ellipseIn: r) : Path(r), with: .color(p.color.opacity(1 - k * 0.3)))
          }
        }
      }
    }
  }
}

/// Ödeme duvarı ve kutlamayı bulunduğu ekranın üstünde gösterir (tam ekran örtülerin altında kalmasın diye her örtüde de kurulur).
struct PaywallHost: ViewModifier {
  @Environment(AppModel.self) private var app
  func body(content: Content) -> some View {
    content.overlay {
      ZStack {
        if let ctx = app.paywall {
          PaywallView(context: ctx).transition(.move(edge: .bottom))
        }
        if let n = app.celebration {
          CelebrationView(credits: n).transition(.opacity)
        }
      }
      .animation(Motion.ease, value: app.paywall)
      .animation(Motion.ease, value: app.celebration)
    }
  }
}

extension View {
  func paywallHost() -> some View { modifier(PaywallHost()) }
}
