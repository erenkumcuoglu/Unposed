import SwiftUI

struct ViewerRequest: Identifiable {
  let id = UUID()
  let order: [UUID]
  let index: Int
  var standalone: [FeedItem] = []
}

/// Ana kabuk: dört bölüm ve yüzen alt bar.
struct MainView: View {
  @Environment(AppModel.self) private var app
  @State private var tab: MainTab = .feed
  @State private var feed = FeedModel()
  @State private var viewer: ViewerRequest?
  @State private var reachBadge = 0
  @State private var chatBadge = 0

  var body: some View {
    ZStack(alignment: .bottom) {
      Group {
        switch tab {
        case .feed: FeedView { order, start in
            viewer = ViewerRequest(order: order.map(\.id), index: order.firstIndex(of: start) ?? 0)
          }
        case .reach: ReachView(badge: $reachBadge) { viewer = $0 }
        case .chats: ChatsView(badge: $chatBadge) { tab = .reach }
        case .profile: ProfileView()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      GlassTabBar(selection: $tab, reachBadge: reachBadge, chatBadge: chatBadge) { app.cameraOpen = true }
        .padding(.bottom, 0)
    }
    .environment(feed)
    .fullScreenCover(item: $viewer) { r in
      ViewerView(order: r.order, index: r.index, standalone: r.standalone).environment(feed).environment(app)
    }
    .onChange(of: app.requestedTab) { _, t in
      if let t { viewer = nil; tab = t; app.requestedTab = nil }
    }
    .task(id: app.revision) { await refreshBadges() }
  }

  private func refreshBadges() async {
    if let r = try? await API.reach() { reachBadge = r.likers.count }
    if let c = try? await API.conversations() { chatBadge = c.count }
  }
}

/// Bölüm başlığı (prototip: .top h1 30px)
struct SectionHeader<Trailing: View>: View {
  let title: String
  @ViewBuilder var trailing: () -> Trailing
  var body: some View {
    HStack {
      Text(title).font(Typo.display(30)).displayTracking(30).foregroundStyle(Palette.paper)
      Spacer()
      trailing()
    }
    .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 12)
  }
}

extension SectionHeader where Trailing == EmptyView {
  init(title: String) { self.init(title: title) { EmptyView() } }
}
