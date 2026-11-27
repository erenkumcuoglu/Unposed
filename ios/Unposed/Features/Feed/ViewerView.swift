import SwiftUI

/// Kare görüntüleyici (#12): tam ekran; sağa dokununca sonraki, sola dokununca önceki kare. Canlı geri sayım.
struct ViewerView: View {
  @Environment(AppModel.self) private var app
  @Environment(FeedModel.self) private var feed
  @Environment(\.dismiss) private var dismiss
  let order: [UUID]
  @State var index: Int
  /// Akış dışından (Erişim) açılan kareler için.
  var standalone: [FeedItem] = []
  @State private var forward = true
  @State private var reporting = false
  @AppStorage("viewer.hinted") private var hinted = false

  private func item(at i: Int) -> FeedItem? {
    guard order.indices.contains(i) else { return nil }
    let id = order[i]
    return feed.items.first { $0.id == id } ?? standalone.first { $0.id == id }
  }

  var body: some View {
    let current = item(at: index)
    ZStack {
      Palette.ink.ignoresSafeArea()
      if let current {
        RemoteImage(path: current.path, placeholder: current.thumbPath)
          .id(current.id)
          .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading), removal: .opacity))
          .ignoresSafeArea()
        LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.85), location: 1)],
                       startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
      }
      // Dokunma alanı: sol üçte bir geri, kalanı ileri.
      GeometryReader { g in
        Color.clear.contentShape(Rectangle())
          .onTapGesture(coordinateSpace: .local) { p in step(p.x < g.size.width / 3 ? -1 : 1) }
      }
      .ignoresSafeArea()
      if let current { overlay(current) }
    }
    .statusBarHidden()
    .toastHost()
    .onAppear {
      feed.adopt(standalone)
      if let c = current, !c.isMine { Task { await API.recordViews([c.id], opened: true) } }
      if !hinted && order.count > 1 { hinted = true; app.show("Sonraki kare için sağa, önceki için sola dokun.") }
    }
    .sheet(isPresented: $reporting) { if let current { ReportSheet(item: current) { reporting = false; dismiss() } } }
  }

  private func overlay(_ c: FeedItem) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      segments(c).padding(.bottom, 10)
      HStack(spacing: 8) {
        Countdown(until: c.expiresAt, suffix: " sonra kaybolur")
          .font(Typo.body(13.5, weight: .semibold)).shadow(color: .black.opacity(0.6), radius: 6)
          .frame(maxWidth: .infinity, alignment: .leading)
        if !c.isMine {
          Menu {
            Button("Bu kareyi raporla") { reporting = true }
            Button("Bu kişiyi engelle", role: .destructive) { Task { await block(c) } }
          } label: {
            Image(systemName: "flag").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
              .background(Circle().fill(.ultraThinMaterial)).environment(\.colorScheme, .dark)
          }
          .foregroundStyle(Palette.paper).accessibilityLabel("Raporla veya engelle")
        }
        RoundIconButton(systemName: "xmark", label: "Kapat") { dismiss() }
      }
      Spacer()
      Text("\(c.displayName), \(c.age)").font(Typo.display(34)).displayTracking(34).foregroundStyle(Palette.paper)
      Text("\(c.cityName) · \(c.likeCount) beğeni").font(Typo.body(15)).foregroundStyle(Palette.paper.opacity(0.85))
        .padding(.top, 4).padding(.bottom, 18)
      if !c.isMine {
        HStack(spacing: 10) {
          Button(c.isMatch ? "Sohbete git" : "Mesaj at") {
            if c.isMatch { app.requestedTab = .chats } else { app.show("Eşleşmeden mesaj sonraki adımda.") }
          }
          .buttonStyle(.pill(.ghost))
          Button { Task { await feed.toggleLike(c.id, app: app) } } label: {
            Image(systemName: c.likedByMe ? "heart.fill" : "heart").font(.system(size: 22, weight: .semibold))
          }
          .buttonStyle(.pill(.accent)).frame(width: 56)
          .accessibilityLabel(c.likedByMe ? "Beğeniyi geri al" : "Beğen")
        }
      }
    }
    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
  }

  /// En fazla 7 bölümlük pencere; geçerli bölüm kalan süreyle dolar.
  private func segments(_ c: FeedItem) -> some View {
    let n = order.count, a = max(0, min(index - 3, n - 7)), b = min(n, a + 7)
    return HStack(spacing: 3) {
      ForEach(a..<b, id: \.self) { i in
        Capsule().fill(.white.opacity(i < index ? 0.75 : 0.28))
          .overlay(alignment: .leading) {
            if i == index {
              TimelineView(.periodic(from: .now, by: 1)) { ctx in
                GeometryReader { g in Capsule().fill(Palette.paper).frame(width: g.size.width * Clock.fraction(until: c.expiresAt, now: ctx.date)) }
              }
            }
          }
          .frame(height: 3).clipShape(Capsule())
      }
    }
    .accessibilityHidden(true)
  }

  private func step(_ d: Int) {
    let next = index + d
    guard next >= 0 else { return }
    guard next < order.count else { dismiss(); return }
    forward = d > 0
    withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.45)) { index = next }
    if let c = item(at: next), !c.isMine { Task { await API.recordViews([c.id], opened: true) } }
  }

  private func block(_ c: FeedItem) async {
    do {
      try await API.block(c.userId)
      feed.remove(user: c.userId)
      dismiss()
      app.show("\(c.displayName) engellendi. Artık birbirinizi görmezsiniz.")
      app.revision += 1
    } catch { app.show(AppError.from(error).localizedDescription) }
  }
}

private struct ReportSheet: View {
  @Environment(AppModel.self) private var app
  let item: FeedItem
  let done: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Neden raporluyorsun?").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
      Text("Raporlar ekibimize gider. Eşiği aşan kareler öncelikle incelenir.").font(Typo.body(15)).foregroundStyle(Palette.muted)
        .padding(.top, 8).padding(.bottom, 12)
      ForEach(ReportReason.allCases, id: \.self) { r in
        Button {
          Task {
            do { try await API.report(item.id, reason: r); app.show("Rapor alındı. Teşekkürler, inceleyeceğiz.") }
            catch { app.show(AppError.from(error).localizedDescription) }
            done()
          }
        } label: {
          Text(r.label).font(Typo.body(16)).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Palette.paper)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
      }
    }
    .padding(.horizontal, 20).padding(.top, 28)
    .presentationDetents([.medium])
    .presentationBackground(Palette.surface)
    .presentationCornerRadius(28)
    .presentationDragIndicator(.visible)
  }
}
