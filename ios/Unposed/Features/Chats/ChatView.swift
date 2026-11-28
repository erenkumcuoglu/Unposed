import Realtime
import Supabase
import SwiftUI

/// Sohbet (#14): gerçek zamanlı yazı ve anlık fotoğraf. Video yok. Her mesaj sayacı 24 saate döndürür.
/// Eşleşmeden mesaj: yanıt gelene kadar tek mesaj, ilk mesajda fotoğraf yok. Kota ve bedeller sunucuda.
struct ChatView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  let otherId: UUID
  @State private var info: ChatInfo?
  @State private var messages: [ChatMessage] = []
  @State private var text = ""
  @State private var sending = false
  @State private var camera = false
  @State private var reporting = false
  @State private var failed = false
  @FocusState private var focused: Bool

  private var cfg: RemoteConfig { app.config }
  private var waiting: Bool { info?.awaitingReply == true }
  /// Fotoğraf yalnızca açık ve yanıt beklemeyen sohbette.
  private var canPhoto: Bool { (info?.isOpen ?? false) && !waiting && info?.incomingRequest == false }

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 6) {
            if let info { note(intro(info)).padding(.bottom, 6) }
            ForEach(messages) { m in bubble(m).id(m.id) }
            if waiting, let info, messages.contains(where: \.mine) {
              note("Mesajın iletildi. \(info.displayName) yanıtlarsa sohbet açılır.").padding(.top, 6)
            }
            Color.clear.frame(height: 4).id("end")
          }
          .padding(.horizontal, 14).padding(.top, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: messages.count) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
        .onAppear { proxy.scrollTo("end", anchor: .bottom) }
      }
      quota
      composer
    }
    .background(Palette.ink.ignoresSafeArea())
    .toastHost()
    .paywallHost()
    .task { await load() }
    .task(id: info?.conversationId) { await listen() }
    .onChange(of: scenePhase) { _, p in if p == .active { Task { await load() } } }
    .fullScreenCover(isPresented: $camera) {
      CameraView(chatSend: { shot in try await sendPhoto(shot) }).environment(app)
    }
    .sheet(isPresented: $reporting) {
      ReportReasonsSheet(subtitle: "Raporlar ekibimize gider ve sohbet incelenir.") { reason in
        Task {
          do { try await API.reportUser(otherId, reason: reason, message: messages.last(where: { !$0.mine })?.id); app.show("Rapor alındı. Teşekkürler, inceleyeceğiz.") }
          catch { app.show(AppError.from(error).errorDescription) }
        }
        reporting = false
      }
    }
  }

  // MARK: Başlık

  private var header: some View {
    HStack(spacing: 10) {
      RoundIconButton(systemName: "chevron.left", label: "Geri", plain: true) { dismiss() }
      ZStack {
        if let e = info?.expiresAt { LifeRing(until: e, lineWidth: 3) } else { Circle().stroke(Palette.line, lineWidth: 3) }
        Group { if let t = info?.thumbPath { RemoteImage(path: t) } else { Palette.raised } }
          .clipShape(Circle()).padding(5)
      }
      .frame(width: 46, height: 46)
      VStack(alignment: .leading, spacing: 1) {
        Text(info.map { "\($0.displayName), \($0.age)" } ?? " ").font(Typo.body(16, weight: .semibold)).lineLimit(1)
        if let e = info?.expiresAt {
          Countdown(until: e, suffix: " kaldı").font(Typo.body(12.5, weight: .medium)).foregroundStyle(Palette.accent)
        } else {
          Text("Henüz sohbet yok").font(Typo.body(12.5)).foregroundStyle(Palette.muted)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Menu {
        Button("Raporla") { reporting = true }
        Button("Engelle", role: .destructive) { Task { await block() } }
      } label: {
        Image(systemName: "flag").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
      }
      .foregroundStyle(Palette.paper).accessibilityLabel("Raporla veya engelle")
    }
    .foregroundStyle(Palette.paper)
    .padding(.horizontal, 8).padding(.vertical, 6)
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
  }

  private func intro(_ i: ChatInfo) -> String {
    if i.isMatch { return "Karşılıklı beğendiniz. Her mesajda süre 24 saate döner; yazıştıkça sohbet kapanmaz." }
    if i.incomingRequest { return "\(i.displayName) sana eşleşmeden yazdı. Yanıtlarsan sohbet açılır." }
    return "Henüz eşleşmediniz. Yanıt gelene kadar tek mesaj hakkın var; fotoğraf gönderemezsin."
  }

  private func note(_ s: String) -> some View {
    Text(s).font(Typo.body(13)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
      .frame(maxWidth: .infinity).padding(.horizontal, 24)
  }

  // MARK: Mesajlar

  @ViewBuilder private func bubble(_ m: ChatMessage) -> some View {
    HStack {
      if m.mine { Spacer(minLength: 60) }
      Group {
        if let path = m.mediaPath {
          RemoteImage(path: path).frame(width: 200, height: 266)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityLabel("Anlık fotoğraf")
        } else {
          Text(m.body ?? "").font(Typo.body(16))
            .padding(.horizontal, 14).padding(.vertical, 10)
            .foregroundStyle(m.mine ? Palette.accentInk : Palette.paper)
            .background(m.mine ? Palette.accent : Palette.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
      }
      .opacity(m.pending ? 0.6 : 1)
      if !m.mine { Spacer(minLength: 60) }
    }
    .transition(.move(edge: .bottom).combined(with: .opacity))
  }

  // MARK: Kota (prototip .quota)

  @ViewBuilder private var quota: some View {
    if let info {
      HStack(spacing: 10) {
        if !info.isOpen || waiting {
          Text("Eşleşmeden mesaj").foregroundStyle(Palette.muted)
          Spacer()
          Text("\(cfg.cost("cost_first_message")) kredi").fontWeight(.semibold).foregroundStyle(Palette.accent)
        } else if let left = app.state?.freeMessagesLeft, left > 0 {
          Text("Bugünkü ücretsiz mesajların").foregroundStyle(Palette.muted)
          Spacer()
          HStack(spacing: 4) {
            ForEach(0..<max(cfg.cost("free_messages_per_day"), left), id: \.self) { i in
              Circle().fill(i < left ? Palette.accent : Palette.line).frame(width: 7, height: 7)
            }
          }
          .accessibilityLabel("\(left) ücretsiz mesaj kaldı")
        } else {
          Text("Ücretsiz hakkın bitti, gece yenilenir").foregroundStyle(Palette.muted)
          Spacer()
          Text("mesaj başı \(cfg.cost("cost_message")) kredi").fontWeight(.semibold).foregroundStyle(Palette.accent)
        }
      }
      .font(Typo.body(12.5))
      .padding(.horizontal, 18).padding(.vertical, 8)
    }
  }

  private var composer: some View {
    HStack(spacing: 8) {
      Button { camera = true } label: {
        Image(systemName: "camera").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44)
          .background(Palette.raised, in: Circle())
      }
      .foregroundStyle(Palette.paper).disabled(!canPhoto).opacity(canPhoto ? 1 : 0.4)
      .accessibilityLabel("Anlık fotoğraf gönder")
      TextField("", text: $text, prompt: Text(waiting ? "Yanıt bekleniyor" : "Bir şey yaz").foregroundStyle(Palette.placeholder), axis: .vertical)
        .lineLimit(1...4)
        .font(Typo.body(16)).tint(Palette.accent).foregroundStyle(Palette.paper)
        .focused($focused)
        .padding(.horizontal, 16).padding(.vertical, 11)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.line))
        .disabled(waiting || info == nil)
        .onChange(of: text) { _, t in if t.count > 400 { text = String(t.prefix(400)) } }
        .submitLabel(.send).onSubmit { Task { await sendText() } }
      Button { Task { await sendText() } } label: {
        Image(systemName: "arrow.right").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44)
          .background(Palette.accent, in: Circle()).foregroundStyle(Palette.accentInk)
      }
      .disabled(sending || waiting || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      .accessibilityLabel("Gönder")
    }
    .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 8)
  }

  // MARK: Veri

  private func load() async {
    do {
      let i = try await API.openChat(otherId)
      info = i
      if let c = i.conversationId {
        let list = try await API.messages(c)
        withAnimation(.easeOut(duration: 0.2)) { messages = list + messages.filter { $0.pending && !list.map(\.id).contains($0.id) } }
      } else {
        messages = messages.filter(\.pending)
      }
    } catch {
      let e = AppError.from(error)
      if case .cancelled = e { return }
      if !failed { failed = true; app.show(e.errorDescription) }
      if e.code == "user_unavailable" { dismiss() }
    }
  }

  /// Gerçek zamanlı: bu sohbete yeni mesaj ya da sohbette değişiklik gelince yeniden yükle.
  private func listen() async {
    guard let c = info?.conversationId else { return }
    let channel = Backend.client.channel("chat-\(c.uuidString.lowercased())")
    let inserts = channel.postgresChange(InsertAction.self, schema: "public", table: "messages",
                                         filter: .eq("conversation_id", value: c.uuidString.lowercased()))
    let updates = channel.postgresChange(UpdateAction.self, schema: "public", table: "conversations",
                                         filter: .eq("id", value: c.uuidString.lowercased()))
    do { try await channel.subscribeWithError() } catch { return }
    await withTaskGroup(of: Void.self) { g in
      g.addTask { for await _ in inserts { await load() } }
      g.addTask { for await _ in updates { await refreshInfo() } }
    }
    await channel.unsubscribe()
  }

  private func refreshInfo() async {
    if let i = try? await API.openChat(otherId) { info = i }
  }

  private func sendText() async {
    let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty, !sending, let info else { return }
    sending = true; defer { sending = false }
    let id = UUID()
    let draft = ChatMessage(id: id, mine: true, body: body, mediaPath: nil, createdAt: .now, pending: true)
    withAnimation(.easeOut(duration: 0.2)) { messages.append(draft) }
    text = ""
    do {
      let r = try await API.send(id: id, to: otherId, body: body, withMedia: false)
      app.apply(r.state)
      await load()
    } catch {
      messages.removeAll { $0.id == id }
      text = body
      handle(error, firstMessage: !info.isOpen)
    }
  }

  private func sendPhoto(_ shot: FramePipeline.Output) async throws {
    guard let me = app.profile?.id else { return }
    let id = UUID()
    do {
      let path = try await API.uploadChatPhoto(message: id, user: me, data: shot.full)
      MediaStore.shared.store(shot.preview, for: path)
      let r = try await API.send(id: id, to: otherId, body: nil, withMedia: true)
      app.apply(r.state)
      await load()
    } catch {
      let e = AppError.from(error)
      if e.code == "insufficient_credits" { camera = false }
      handle(error, firstMessage: false)
      throw e
    }
  }

  private func handle(_ error: Error, firstMessage: Bool) {
    let e = AppError.from(error)
    if e.code == "insufficient_credits" { app.paywall = firstMessage ? .first : .message; Task { await app.refreshQuietly() } } else { app.show(e.errorDescription) }
  }

  private func block() async {
    do {
      try await API.block(otherId)
      dismiss()
      app.show("\(info?.displayName ?? "Kişi") engellendi. Artık birbirinizi görmezsiniz.")
      app.revision += 1
    } catch { app.show(AppError.from(error).errorDescription) }
  }
}

/// Raporlama nedenleri (kare ve sohbet için ortak).
struct ReportReasonsSheet: View {
  let subtitle: String
  let pick: (ReportReason) -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Neden raporluyorsun?").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
      Text(subtitle).font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.top, 8).padding(.bottom, 12)
      ForEach(ReportReason.allCases, id: \.self) { r in
        Button { pick(r) } label: {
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
