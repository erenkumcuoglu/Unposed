import SwiftUI

/// Sohbet listesi. Mesajlaşma ekranı sonraki bacakta (#14); şimdilik eşleşmeler ve kalan süreleri.
struct ChatsView: View {
  @Environment(AppModel.self) private var app
  @Binding var badge: Int
  let showLikers: () -> Void
  @State private var list: [ConversationSummary]?

  var body: some View {
    VStack(spacing: 0) {
      SectionHeader(title: "Sohbet")
      ScrollView {
        if let list, list.isEmpty {
          EmptyCard(title: "Henüz sohbet yok.", message: "Seni beğenen birini sen de beğenirsen sohbet açılır.") {
            Button("Seni beğenenlere bak", action: showLikers).buttonStyle(.pill(.ghost, height: 46))
          }
          .padding(.horizontal, 18)
        }
        ForEach(list ?? []) { c in
          Button { app.show("Sohbet sonraki adımda.") } label: {
            HStack(spacing: 12) {
              ZStack {
                LifeRing(until: c.expiresAt)
                Group { if let t = c.thumbPath { RemoteImage(path: t) } else { Palette.raised } }
                  .frame(width: 46, height: 46).clipShape(Circle())
              }
              .frame(width: 58, height: 58)
              VStack(alignment: .leading, spacing: 2) {
                Text(c.displayName).font(Typo.body(15, weight: .semibold)).lineLimit(1)
                Text(c.lastMessage ?? "Eşleştiniz. İlk mesajı sen yaz.").font(Typo.body(13)).foregroundStyle(Palette.muted).lineLimit(1)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              Countdown(until: c.expiresAt).font(Typo.display(13)).foregroundStyle(Palette.accent)
            }
            .foregroundStyle(Palette.paper)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
        Color.clear.frame(height: 120)
      }
      .scrollIndicators(.hidden)
      .refreshable { await load() }
    }
    .task(id: app.revision) { await load() }
  }

  private func load() async {
    if let l = try? await API.conversations() { list = l; badge = l.count }
  }
}
