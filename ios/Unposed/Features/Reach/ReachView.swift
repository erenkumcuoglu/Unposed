import SwiftUI

/// Erişim (#13): karenin kalan süresi, gören / açan / beğenen sayıları ve seni beğenenler.
struct ReachView: View {
  @Environment(AppModel.self) private var app
  @Binding var badge: Int
  let open: (ViewerRequest) -> Void
  @State private var reach: Reach?

  var body: some View {
    VStack(spacing: 0) {
      SectionHeader(title: "Erişim")
      ScrollView {
        if let s = reach?.photo {
          VStack(spacing: 18) {
            ZStack {
              LifeRing(until: s.expiresAt, lineWidth: 3)
              RemoteImage(path: s.thumbPath).clipShape(Circle()).padding(14)
                .overlay(Circle().fill(Palette.ink.opacity(0.58)).padding(14))
              VStack(spacing: 2) {
                Countdown(until: s.expiresAt).font(Typo.display(34))
                Text("sonra kaybolur").font(Typo.body(12.5)).foregroundStyle(Palette.paper.opacity(0.8))
              }
            }
            .frame(width: 196, height: 196)
            HStack(spacing: 10) {
              stat("eye", s.seen, "Gören")
              stat("hand.point.up", s.opened, "Açan")
              stat("heart.fill", s.likes, "Beğenen", accent: true)
            }
          }
          .padding(.horizontal, 18).padding(.top, 6)
        } else if reach != nil {
          EmptyCard(title: "Erişim için bir kare gerek.", message: "Kaç kişinin gördüğünü, açtığını ve beğendiğini burada izlersin.") {
            Button("İlk kareni çek") { app.cameraOpen = true }.buttonStyle(.pill(.accent, height: 46))
          }
          .padding(.horizontal, 18)
        }
        Text("Seni beğenenler").font(Typo.display(20)).displayTracking(20).foregroundStyle(Palette.paper)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 10)
        let likers = reach?.likers ?? []
        if likers.isEmpty {
          Text("Şimdilik yeni beğeni yok. Karen yükseldikçe burası dolar.").font(Typo.body(14)).foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
        } else {
          LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 12) {
            ForEach(likers) { l in
              Button { openLiker(l, all: likers) } label: {
                VStack(alignment: .leading, spacing: 6) {
                  Group {
                    if let p = l.photo { RemoteImage(path: p.thumbPath) } else { Rectangle().fill(Palette.raised) }
                  }
                  .aspectRatio(3 / 4, contentMode: .fit)
                  .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                  Text("\(l.displayName), \(l.age)").font(Typo.body(13, weight: .medium)).lineLimit(1).foregroundStyle(Palette.paper)
                }
              }
              .buttonStyle(.plain).disabled(l.photo == nil)
            }
          }
          .padding(.horizontal, 18)
        }
        Color.clear.frame(height: 120)
      }
      .scrollIndicators(.hidden)
      .refreshable { await load() }
    }
    .task(id: app.revision) { await load() }
  }

  private func load() async {
    if let r = try? await API.reach() { reach = r; badge = r.likers.count }
  }

  private func stat(_ icon: String, _ n: Int, _ label: String, accent: Bool = false) -> some View {
    HStack(spacing: 8) {
      Image(systemName: icon).font(.system(size: 17)).foregroundStyle(accent ? Palette.accent : Palette.muted)
      Text(n.formatted(.number.locale(Locale(identifier: "tr_TR")))).font(Typo.display(19)).monospacedDigit()
    }
    .frame(maxWidth: .infinity, minHeight: 52)
    .background(Palette.surface, in: Capsule()).overlay(Capsule().strokeBorder(Palette.line))
    .accessibilityElement(children: .combine).accessibilityLabel("\(label): \(n)")
  }

  /// Beğenenin karesini görüntüleyicide açar; beğenirsen eşleşme açılır.
  private func openLiker(_ l: Reach.Liker, all: [Reach.Liker]) {
    let items: [FeedItem] = all.compactMap { x in
      guard let p = x.photo else { return nil }
      return FeedItem(photoId: p.id, userId: x.userId, displayName: x.displayName, age: x.age, cityName: p.cityName,
                      likeCount: p.likeCount, likedByMe: false, isMine: false, isMatch: false, boosted: false,
                      createdAt: p.expiresAt.addingTimeInterval(-86_400), expiresAt: p.expiresAt, path: p.path, thumbPath: p.thumbPath)
    }
    guard let i = items.firstIndex(where: { $0.userId == l.userId }) else { return }
    open(ViewerRequest(order: items.map(\.id), index: i, standalone: items))
  }
}
