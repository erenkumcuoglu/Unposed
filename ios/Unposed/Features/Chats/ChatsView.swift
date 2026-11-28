import SwiftUI

/// Sohbet listesi: her sohbette kalan süre çemberi, canlı sayaç, son mesaj ve okunmamış sayısı.
struct ChatsView: View {
  @Environment(AppModel.self) private var app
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
          Button { app.openChat(with: c.otherId) } label: { row(c) }.buttonStyle(.plain)
        }
        Color.clear.frame(height: 120)
      }
      .scrollIndicators(.hidden)
      .refreshable { await load() }
    }
    .task(id: app.chatRevision) { await load() }
    .task(id: app.revision) { await load() }
  }

  private func row(_ c: ConversationSummary) -> some View {
    HStack(spacing: 12) {
      ZStack {
        LifeRing(until: c.expiresAt)
        Group { if let t = c.thumbPath { RemoteImage(path: t) } else { Palette.raised } }
          .frame(width: 46, height: 46).clipShape(Circle())
      }
      .frame(width: 58, height: 58)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(c.displayName).font(Typo.body(15, weight: .semibold)).lineLimit(1)
          if c.incomingRequest { tag("Eşleşmeden") }
        }
        Text(subtitle(c)).font(Typo.body(13, weight: c.unread > 0 ? .semibold : .regular))
          .foregroundStyle(c.unread > 0 ? Palette.paper : Palette.muted).lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 4) {
        Countdown(until: c.expiresAt).font(Typo.display(13)).foregroundStyle(Palette.accent)
        if c.unread > 0 {
          Text("\(c.unread)").font(Typo.body(12, weight: .bold)).monospacedDigit().foregroundStyle(Palette.accentInk)
            .frame(minWidth: 20, minHeight: 20).padding(.horizontal, 4).background(Palette.accent, in: Capsule())
        }
      }
    }
    .foregroundStyle(Palette.paper)
    .padding(.horizontal, 18).padding(.vertical, 10)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private func subtitle(_ c: ConversationSummary) -> String {
    guard let last = c.lastMessage else { return "Eşleştiniz. İlk mesajı sen yaz." }
    if c.awaitingReply { return "Yanıt bekleniyor" }
    return (c.lastMine == true ? "Sen: " : "") + last
  }

  private func tag(_ s: String) -> some View {
    Text(s).font(Typo.body(10.5, weight: .semibold)).foregroundStyle(Palette.accent)
      .padding(.horizontal, 6).padding(.vertical, 2).overlay(Capsule().strokeBorder(Palette.accent.opacity(0.6)))
  }

  private func load() async {
    if let l = try? await API.conversations() { list = l }
  }
}
