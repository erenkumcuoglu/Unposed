import SwiftUI

/// Akış: şehir bazlı, beğeni sıralı ızgara (#11). İlk kare 2×2, her karede kalan süre çizgisi ve süre azaldıkça solma.
struct FeedView: View {
  @Environment(AppModel.self) private var app
  @Environment(FeedModel.self) private var feed
  let open: (_ order: [FeedItem], _ start: FeedItem) -> Void
  @State private var citySheet = false
  @State private var filterSheet = false

  private var filterOn: Bool { (app.state?.filter).map { $0.until > .now && $0.gender != "all" } ?? false }

  private var cityName: String { app.profile?.feedCity?.name ?? app.profile?.homeCity?.name ?? "" }
  private var others: [FeedItem] { feed.items.filter { !$0.isMine } }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        Wordmark(size: 26).frame(maxWidth: .infinity, alignment: .leading)
        Chip(action: { citySheet = true }) {
          Image(systemName: "mappin").font(.system(size: 14, weight: .medium)); Text(cityName)
        }
        .accessibilityLabel("Şehri değiştir, şu an \(cityName)")
        Chip(live: filterOn, iconOnly: true, action: { filterSheet = true }) {
          Image(systemName: "line.3.horizontal.decrease").font(.system(size: 16, weight: .medium))
        }
        .accessibilityLabel(filterOn ? "Filtre açık, değiştir" : "Filtrele")
        CreditChip(balance: app.state?.balance ?? 0) { app.paywall = .general }
      }
      .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 12)

      ScrollView {
        if app.activePhoto == nil {
          Button { app.cameraOpen = true } label: {
            HStack(spacing: 12) {
              Image(systemName: "camera").font(.system(size: 20)).foregroundStyle(Palette.accent)
              (Text("Şu an yayında karen yok.").fontWeight(.semibold) + Text(" Akışı görebilirsin; beğenmek için bir kare paylaş."))
                .font(Typo.body(13.5)).multilineTextAlignment(.leading)
              Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.paper)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.line))
          }
          .buttonStyle(.plain).padding(.horizontal, 18).padding(.bottom, 12)
        }
        if !feed.items.isEmpty { grid }
        if feed.loaded && others.isEmpty {
          EmptyCard(title: "\(cityName) akışında şu an kare yok.", message: "Filtreni gevşet ya da başka bir şehre bak.") {
            Button("Şehri değiştir") { citySheet = true }.buttonStyle(.pill(.ghost, height: 46))
          }
          .padding(.horizontal, 15).padding(.top, 12)
        }
        Color.clear.frame(height: 110)
      }
      .scrollIndicators(.hidden)
      .refreshable { await feed.load() }
    }
    .task(id: app.revision) { await feed.load() }
    .sheet(isPresented: $citySheet) { CitySheet() }
    .sheet(isPresented: $filterSheet) { FilterSheet() }
  }

  /// 3 sütun; ilk kare 2 sütun × 2 satır.
  private var grid: some View {
    MosaicLayout(gap: 3) {
      ForEach(feed.items) { tile($0) }
    }
    .padding(.horizontal, 3)
  }

  private func tile(_ item: FeedItem) -> some View {
    Button { open(feed.items, item) } label: { FeedTile(item: item) }
      .buttonStyle(.plain)
      .accessibilityLabel("\(item.displayName), \(item.age), \(item.likeCount) beğeni")
  }
}

struct FeedTile: View {
  let item: FeedItem
  var body: some View {
    TimelineView(.periodic(from: .now, by: 30)) { ctx in
      let left = Clock.fraction(until: item.expiresAt, now: ctx.date)
      ZStack(alignment: .bottomLeading) {
        RemoteImage(path: item.thumbPath).saturation(0.3 + 0.7 * left)
        LinearGradient(stops: [.init(color: .clear, location: 0.54), .init(color: .black.opacity(0.7), location: 1)],
                       startPoint: .top, endPoint: .bottom)
        HStack(spacing: 4) {
          Image(systemName: "heart.fill").font(.system(size: 11))
          Text("\(item.likeCount)").monospacedDigit()
        }
        .font(Typo.body(12.5, weight: .semibold)).foregroundStyle(Palette.paper)
        .padding(.leading, 8).padding(.bottom, 9)
        GeometryReader { g in
          Rectangle().fill(Palette.paper).frame(width: g.size.width * left, height: 3)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
      }
      .overlay(alignment: .topTrailing) {
        if let m = item.mood.flatMap(Mood.init(rawValue:)) { MoodSticker(mood: m, compact: true).padding(6) }
      }
      .overlay(alignment: .topLeading) {
        if item.boosted {
          Text("Öne çıkarıldı").font(Typo.body(10.5, weight: .semibold)).foregroundStyle(Palette.accentInk)
            .padding(.horizontal, 7).padding(.vertical, 3).background(Palette.accent, in: Capsule()).padding(6)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
      .overlay { if item.isMine { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.accent, lineWidth: 2) } }
    }
  }
}

/// Prototipteki ızgara: ilk öğe 2×2, sonrakiler 3 sütunda 3:4.
struct MosaicLayout: Layout {
  var gap: CGFloat

  private func frames(width: CGFloat, count: Int) -> (rects: [CGRect], height: CGFloat) {
    let col = (width - gap * 2) / 3, h = col * 4 / 3
    var rects: [CGRect] = []
    for k in 0..<count {
      switch k {
      case 0: rects.append(CGRect(x: 0, y: 0, width: col * 2 + gap, height: h * 2 + gap))
      case 1, 2: rects.append(CGRect(x: (col + gap) * 2, y: CGFloat(k - 1) * (h + gap), width: col, height: h))
      default:
        let j = k - 3
        rects.append(CGRect(x: CGFloat(j % 3) * (col + gap), y: CGFloat(2 + j / 3) * (h + gap), width: col, height: h))
      }
    }
    return (rects, rects.map(\.maxY).max() ?? 0)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let w = proposal.width ?? 390
    return CGSize(width: w, height: frames(width: w, count: subviews.count).height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let rects = frames(width: bounds.width, count: subviews.count).rects
    for (s, r) in zip(subviews, rects) {
      s.place(at: CGPoint(x: bounds.minX + r.minX, y: bounds.minY + r.minY), proposal: ProposedViewSize(r.size))
    }
  }
}
