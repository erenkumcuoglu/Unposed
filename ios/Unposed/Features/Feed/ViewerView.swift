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
  @State private var confirmDelete = false
  /// Aşağı sürükleyince kapanma (Instagram gibi): kare parmağı izler, bırakınca ya kapanır ya geri yerine oturur.
  @State private var drag: CGSize = .zero
  private var dragProgress: Double { min(1, max(0, drag.height / 400)) }
  @AppStorage("viewer.hinted") private var hinted = false

  private func item(at i: Int) -> FeedItem? {
    guard order.indices.contains(i) else { return nil }
    let id = order[i]
    return feed.items.first { $0.id == id } ?? standalone.first { $0.id == id }
  }

  var body: some View {
    let current = item(at: index)
    ZStack {
      Palette.ink.opacity(1 - dragProgress).ignoresSafeArea()
      ZStack {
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
      }
      .mask { RoundedRectangle(cornerRadius: drag == .zero ? 0 : 28, style: .continuous).ignoresSafeArea() }
      .ignoresSafeArea()
      .scaleEffect(1 - dragProgress * 0.25)
      .offset(x: drag.width * 0.4, y: max(0, drag.height))
      if let current {
        overlay(current)
          .opacity(1 - dragProgress * 2)
          .offset(x: drag.width * 0.4, y: max(0, drag.height))
      }
    }
    .simultaneousGesture(
        DragGesture(minimumDistance: 14)
          .onChanged { v in
            // Yalnızca aşağı doğru, dikey ağırlıklı sürükleme.
            guard v.translation.height > 0, abs(v.translation.height) > abs(v.translation.width) else { return }
            drag = v.translation
          }
          .onEnded { v in
            if drag.height > 120 || v.predictedEndTranslation.height > 380 {
              withAnimation(.easeOut(duration: 0.18)) { drag.height += 300 }
              dismiss()
            } else {
              withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { drag = .zero }
            }
          }
      )
    .presentationBackground(.clear)
    .statusBarHidden()
    .toastHost()
    .paywallHost()
    .onAppear {
      feed.adopt(standalone)
      if let c = current, !c.isMine { Task { await API.recordViews([c.id], opened: true) } }
      if !hinted && order.count > 1 { hinted = true; app.show("Sonraki kare için sağa, önceki için sola dokun.") }
    }
    .confirmationDialog("Karen silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
      Button("Kareyi sil", role: .destructive) { Task { await deleteOwn() } }
    } message: {
      Text(PhotoDeleteCopy.message)
    }
    .sheet(isPresented: $reporting) {
      if let current {
        ReportReasonsSheet(subtitle: "Raporlar ekibimize gider. Eşiği aşan kareler öncelikle incelenir.") { r in
          Task {
            do { try await API.report(current.id, reason: r); app.show("Rapor alındı. Teşekkürler, inceleyeceğiz.") }
            catch { app.show(AppError.from(error).errorDescription) }
          }
          reporting = false; dismiss()
        }
      }
    }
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
        if c.isMine {
          RoundIconButton(systemName: "trash", label: "Kareyi sil") { confirmDelete = true }
        }
        RoundIconButton(systemName: "xmark", label: "Kapat") { dismiss() }
      }
      if let m = c.mood.flatMap(Mood.init(rawValue:)) {
        MoodSticker(mood: m).padding(.top, 16)
      }
      Spacer()
      if let note = c.note {
        Text("“\(note)”").font(Typo.body(17, weight: .medium)).foregroundStyle(Palette.paper)
          .padding(.horizontal, 14).padding(.vertical, 10)
          .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
          .environment(\.colorScheme, .dark)
          .padding(.bottom, 12)
      }
      Text("\(c.displayName), \(c.age)").font(Typo.display(34)).displayTracking(34).foregroundStyle(Palette.paper)
      Text("\(c.cityName) · \(c.likeCount) beğeni").font(Typo.body(15)).foregroundStyle(Palette.paper.opacity(0.85))
        .padding(.top, 4).padding(.bottom, 18)
      if !c.isMine {
        HStack(spacing: 10) {
          Button(c.isMatch ? "Sohbete git" : "Mesaj at") { app.openChat(with: c.userId) }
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

  private func deleteOwn() async {
    do {
      app.apply(try await API.deletePhoto())
      dismiss()
      app.show("Karen silindi.")
    } catch { app.show(AppError.from(error).errorDescription) }
  }

  private func block(_ c: FeedItem) async {
    do {
      try await API.block(c.userId)
      feed.remove(user: c.userId)
      dismiss()
      app.show("\(c.displayName) engellendi. Artık birbirinizi görmezsiniz.")
      app.revision += 1
    } catch { app.show(AppError.from(error).errorDescription) }
  }
}

/// Karenin üstünde duygu etiketi (çıkartma gibi, hafif eğik).
struct MoodSticker: View {
  let mood: Mood
  var compact = false
  var body: some View {
    HStack(spacing: compact ? 0 : 6) {
      Text(mood.emoji).font(.system(size: compact ? 16 : 22))
      if !compact { Text(mood.label).font(Typo.body(14, weight: .semibold)).foregroundStyle(Palette.ink) }
    }
    .padding(.horizontal, compact ? 5 : 12).padding(.vertical, compact ? 3 : 7)
    .background(Palette.paper, in: Capsule())
    .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
    .rotationEffect(.degrees(compact ? 0 : -6))
    .accessibilityLabel("Duygu: \(mood.label)")
  }
}

enum PhotoDeleteCopy {
  static let message = "Karen akıştan hemen kalkar. Yeni bir kare paylaşana kadar kimseyi beğenemez ve yeni kimseye yazamazsın; açık sohbetlerin sürer."
}
