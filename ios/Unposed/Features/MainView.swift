import Realtime
import Supabase
import SwiftUI

struct ChatTarget: Identifiable { let id: UUID }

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
  @State private var chat: ChatTarget?
  @State private var adConsent = false

  var body: some View {
    ZStack(alignment: .bottom) {
      Group {
        switch tab {
        case .feed: FeedView { order, start in
            viewer = ViewerRequest(order: order.map(\.id), index: order.firstIndex(of: start) ?? 0)
          }
        case .reach: ReachView(badge: $reachBadge) { viewer = $0 }
        case .chats: ChatsView { tab = .reach }
        case .profile: ProfileView()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      GlassTabBar(selection: $tab, reachBadge: reachBadge, chatBadge: app.state?.unread ?? 0) { app.cameraOpen = true }
        .padding(.bottom, 0)
    }
    .environment(feed)
    .fullScreenCover(item: $viewer) { r in
      ViewerView(order: r.order, index: r.index, standalone: r.standalone).environment(feed).environment(app)
    }
    .sheet(isPresented: Binding(get: { app.inviteOpen }, set: { app.inviteOpen = $0 })) { InviteSheet().environment(app) }
    .fullScreenCover(item: $chat, onDismiss: { app.chatRevision += 1 }) { t in
      ChatView(otherId: t.id).environment(app)
    }
    .onChange(of: app.requestedTab) { _, t in
      if let t { viewer = nil; tab = t; app.requestedTab = nil }
    }
    .onChange(of: app.chatRequest) { _, u in
      guard let u else { return }
      app.chatRequest = nil
      if viewer != nil {
        viewer = nil
        Task { try? await Task.sleep(for: .milliseconds(450)); chat = ChatTarget(id: u) }
      } else {
        chat = ChatTarget(id: u)
      }
    }
    .onAppear {
      // Bildirime dokununca: mesaj ve eşleşme sohbeti, beğeni Erişim'i açar.
      Push.shared.onOpen = { kind, ref in
        if kind == "like" { app.requestedTab = .reach } else if let ref { app.openChat(with: ref) }
      }
      Push.shared.deliverPending()
    }
    .onDisappear { Push.shared.onOpen = nil }
    .task {
      // Reklam ölçümü rızası: kayıt bittikten sonra bir kez (anahtarlar girilmemişse hiç sorulmaz).
      try? await Task.sleep(for: .seconds(1))
      if AdMeasurement.shared.shouldAsk { adConsent = true }
    }
    .fullScreenCover(isPresented: $adConsent) { AdConsentView { adConsent = false } }
    .task(id: app.revision) { await refreshBadges() }
    .task(id: app.chatRevision) { await refreshState() }
    .task { await listenConversations() }
  }

  private func refreshBadges() async {
    if let r = try? await API.reach() { reachBadge = r.likers.count }
  }

  /// Okunmamış sayısı my_state'ten gelir; sohbetler değişince yalnızca durum yenilenir.
  private func refreshState() async {
    if let s = try? await API.myState(), s.unread != app.state?.unread { app.apply(s) }
  }

  /// Gerçek zamanlı: kullanıcının sohbetlerinde yeni mesaj olunca liste ve rozet yenilenir. Satırları RLS süzer.
  private func listenConversations() async {
    let channel = Backend.client.channel("my-conversations")
    let changes = channel.postgresChange(AnyAction.self, schema: "public", table: "conversations")
    do { try await channel.subscribeWithError() } catch { return }
    for await _ in changes { app.chatRevision += 1 }
    await channel.unsubscribe()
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
