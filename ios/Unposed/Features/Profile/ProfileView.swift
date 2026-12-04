import SwiftUI
import UserNotifications

/// Profil ve ayarlar (#16): aktif kare ve kalan süre, öne çıkarma ve süre uzatma, davet, kredi,
/// bildirimler, engellenenler, kurallar, çıkış ve hesap silme.
struct ProfileView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase
  @State private var confirmSignOut = false
  @State private var blocked = false
  @State private var adDetails = false
  @State private var deleting = false
  @State private var captioning = false
  @State private var confirmPhotoDelete = false
  @State private var busy = false
  @State private var notifications: UNAuthorizationStatus?
  @State private var notificationSheet = false
  @State private var ads = AdMeasurement.shared

  var body: some View {
    let p = app.profile
    VStack(spacing: 0) {
      SectionHeader(title: "Profil") {
        CreditChip(balance: app.state?.balance ?? 0, suffix: "kredi") { app.paywall = .general }
      }
      ScrollView {
        if let photo = app.activePhoto, let p {
          card(photo, p)
          HStack(spacing: 10) {
            Button { Task { await boost() } } label: { costLabel("Öne çıkar", cost: app.config.cost("cost_boost")) }
              .buttonStyle(.pill(.ghost, height: 50))
            Button { Task { await extend() } } label: { costLabel("Süreyi uzat", cost: app.config.cost("cost_life")) }
              .buttonStyle(.pill(.ghost, height: 50))
          }
          .disabled(busy)
          .padding(.horizontal, 18).padding(.top, 10)
          list {
            if photo.captionLocked != true {
              Button { captioning = true } label: { row("Duygu ve not ekle", chevron: true) }
              divider
            }
            Button { confirmPhotoDelete = true } label: { row("Kareyi sil", tint: Palette.danger) }
          }
        } else if let p {
          EmptyCard(title: "\(p.displayName), \(p.age) · \(p.homeCity?.name ?? "")",
                    message: "Şu an yayında karen yok. Profil fotoğrafın, çektiğin son karedir.") {
            Button("Kare çek") { app.cameraOpen = true }.buttonStyle(.pill(.accent, height: 46))
          }
          .padding(.horizontal, 18)
        }
        InvitePromoCard { app.inviteOpen = true }.padding(.horizontal, 18)
        list {
          Button { app.paywall = .general } label: { row("Kredi al", detail: "\(app.state?.balance ?? 0) kredi") }
        }
        list {
          // Push sağlayıcısı bağlanana kadar gizli (yayın oturumu, Android ile aynı; 2026-12-02).
          if AppInfo.pushEnabled {
            Button { notificationSheet = true } label: { row("Bildirimler", detail: notificationLabel) }
            divider
          }
          if ads.configured {
            Button { Task { await toggleAds() } } label: { row("Reklam ölçümü", detail: ads.enabled ? "Açık" : "Kapalı") }
            divider
          }
          if app.lock.available {
            Button { Task { await app.lock.setEnabled(!app.lock.enabled) } } label: {
              row("\(app.lock.methodName.capitalizedFirst) kilidi", detail: app.lock.enabled ? "Açık" : "Kapalı")
            }
            divider
          }
          Button { blocked = true } label: { row("Engellenenler", chevron: true) }
          divider
          Button { openURL(AppInfo.community) } label: { row("Topluluk kuralları", chevron: true) }
        }
        list {
          Button { openURL(AppInfo.terms) } label: { row("Kullanım şartları", chevron: true) }
          divider
          Button { openURL(AppInfo.privacy) } label: { row("Gizlilik politikası", chevron: true) }
          divider
          Button { openURL(AppInfo.kvkk) } label: { row("KVKK aydınlatma metni", chevron: true) }
          if let mail = AppInfo.supportEmail {
            divider
            Button { if let u = URL(string: "mailto:\(mail)") { openURL(u) } } label: { row("Destek", detail: mail) }
          }
        }
        list {
          Button { confirmSignOut = true } label: { row("Çıkış yap") }
          divider
          Button { deleting = true } label: { row("Hesabı sil", tint: Palette.danger) }
        }
        #if DEBUG
        Text("Hata ayıklama derlemesi · yerel sunucu").font(Typo.body(12)).foregroundStyle(Palette.muted).padding(.top, 14)
        #endif
        Color.clear.frame(height: 120)
      }
      .scrollIndicators(.hidden)
    }
    .confirmationDialog("Çıkış yapılsın mı?", isPresented: $confirmSignOut, titleVisibility: .visible) {
      Button("Çıkış yap", role: .destructive) { Task { await app.signOut() } }
    }
    .sheet(isPresented: $captioning) { CaptionSheet() }
    .confirmationDialog("Karen silinsin mi?", isPresented: $confirmPhotoDelete, titleVisibility: .visible) {
      Button("Kareyi sil", role: .destructive) {
        Task {
          do { app.apply(try await API.deletePhoto()); app.show("Karen silindi.") }
          catch { app.show(AppError.from(error).errorDescription) }
        }
      }
    } message: { Text(PhotoDeleteCopy.message) }
    .sheet(isPresented: $blocked) { BlockedSheet() }
    .sheet(isPresented: $adDetails) { AdConsentDetailsView { Task { await enableAds() } } }
    .sheet(isPresented: $notificationSheet, onDismiss: { Task { notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus } }) { NotificationsSheet() }
    .sheet(isPresented: $deleting) { DeleteAccountSheet() }
    .task(id: scenePhase) { notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
  }

  private func card(_ photo: ActivePhoto, _ p: Profile) -> some View {
    ZStack(alignment: .bottomLeading) {
      RemoteImage(path: photo.path, placeholder: photo.thumbPath)
      LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.8), location: 1)],
                     startPoint: .top, endPoint: .bottom)
      VStack(alignment: .leading, spacing: 4) {
        if let note = photo.note {
          Text("“\(note)”").font(Typo.body(15, weight: .medium)).padding(.bottom, 6)
        }
        Text("\(p.displayName), \(p.age)").font(Typo.display(30)).displayTracking(30)
        HStack(spacing: 0) {
          Text("\(p.homeCity?.name ?? "") · ")
          Countdown(until: photo.expiresAt, suffix: " kaldı")
        }
        .font(Typo.body(14)).foregroundStyle(Palette.paper.opacity(0.85))
      }
      .padding(.horizontal, 18).padding(.bottom, 16)
    }
    .overlay(alignment: .topTrailing) {
      if let m = photo.mood.flatMap(Mood.init(rawValue:)) { MoodSticker(mood: m).padding(14) }
    }
    .overlay(alignment: .topLeading) {
      if let until = photo.boostedUntil, until > .now {
        HStack(spacing: 0) { Text("Öne çıkarıldı · "); Countdown(until: until) }
          .font(Typo.body(12, weight: .semibold)).foregroundStyle(Palette.accentInk)
          .padding(.horizontal, 9).padding(.vertical, 4).background(Palette.accent, in: Capsule()).padding(14)
      }
    }
    .aspectRatio(4 / 5, contentMode: .fit)
    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    .padding(.horizontal, 18)
  }

  private func costLabel(_ title: String, cost: Int) -> some View {
    HStack(spacing: 6) {
      Text(title)
      Text("\(cost) kredi").font(Typo.body(13)).foregroundStyle(Palette.muted)
    }
  }

  private func boost() async {
    busy = true; defer { busy = false }
    let m = app.config.cost("boost_minutes")
    if await app.spend(.boost, { try await API.boost() }) {
      app.show(m == 60 ? "Karen bir saat boyunca akışın tepesinde." : "Karen \(m) dakika boyunca akışın tepesinde.")
    }
  }

  private func extend() async {
    busy = true; defer { busy = false }
    if await app.spend(.life, { try await API.extendPhoto() }) {
      app.show("Karenin ömrüne \(app.config.cost("life_extend_hours")) saat eklendi.")
    }
  }

  private var notificationLabel: String {
    switch notifications {
    case .authorized, .provisional, .ephemeral: "Açık"
    case .denied: "Kapalı"
    default: "Aç"
    }
  }

  /// Reklam ölçümü: kapatınca olay gönderimi durur. Sistem ayarında izin kapalıysa Ayarlar açılır.
  private func toggleAds() async {
    // Açarken önce tam metin gösterilir (rıza bilgilendirilmiş olmalı); kapatmak tek dokunuş.
    if !ads.enabled { adDetails = true; return }
    _ = await ads.setEnabled(false)
  }

  private func enableAds() async {
    if !(await ads.setEnabled(true)) {
      openURL(URL(string: UIApplication.openSettingsURLString)!)
    }
  }

  private var divider: some View { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16) }

  private func list<C: View>(@ViewBuilder _ content: () -> C) -> some View {
    VStack(spacing: 0) { content() }
      .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .padding(.horizontal, 18).padding(.top, 10)
  }

  private func row(_ title: String, detail: String? = nil, chevron: Bool = false, tint: Color = Palette.paper) -> some View {
    HStack {
      Text(title).font(Typo.body(16)).foregroundStyle(tint)
      Spacer()
      if let detail { Text(detail).font(Typo.body(15)).foregroundStyle(Palette.muted) }
      if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted) }
    }
    .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
  }
}
