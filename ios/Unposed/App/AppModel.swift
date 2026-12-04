import Foundation
import Observation
import Supabase

enum Phase: Equatable {
  case loading
  case misconfigured
  case splash
  case signIn
  case setup
  case appLockOffer // ilk açılışta bir kez: Face ID kilidi ister misin?
  case location     // konum izni istenir (ilk kez)
  case cityPick     // izin yok ya da il bulunamadı: ili listeden seçer (kayıtta bir kez, d27)
  case main
}

/// Uygulamanın tek durum kaynağı: oturum, profil, etkin kare, bakiye ve uzaktan ayarlar.
@MainActor
@Observable
final class AppModel {
  var phase: Phase = .loading
  @ObservationIgnored private var identified: UUID?
  var state: AppState?
  var toast: Toast?
  var cameraOpen = false
  /// Bir bildirimden sekme değiştirmek için (ör. "Sohbete başla").
  var requestedTab: MainTab?
  /// Sunucuyla değişen her şeyde artar; ekranlar buna bakıp yenilenir.
  var revision = 0
  /// Sohbetlerde değişiklik (gerçek zamanlı): liste ve rozetler yenilenir.
  var chatRevision = 0
  /// Açılacak sohbet (karşı kişinin kimliği).
  var chatRequest: UUID?
  /// Ödeme duvarı (bağlama göre ilgili faydada açılır) ve satın alma sonrası kutlama.
  var paywall: PaywallContext?
  /// Davet ekranı (Profil kartı ve ödeme ekranından açılır).
  var inviteOpen = false
  var celebration: Int?

  let location = LocationService()
  let lock = AppLock()
  /// Kayıt yarım kaldıysa yeni açılışta oturum atılır ve tanıtım baştan gösterilir.
  private var restartingOnboarding = false
  private var authTask: Task<Void, Never>?

  var profile: Profile? { state?.profile }
  var activePhoto: ActivePhoto? {
    guard let p = state?.activePhoto, p.expiresAt > .now else { return nil }
    return p
  }
  var config: RemoteConfig { state?.config ?? RemoteConfig() }

  func start() {
    guard Backend.configured else { phase = .misconfigured; return }
    authTask = Task { [weak self] in
      for await (event, session) in Backend.client.auth.authStateChanges {
        guard let self else { return }
        switch event {
        case .initialSession, .signedIn:
          if session != nil { await self.refresh() } else if self.phase == .loading { self.phase = .splash }
        case .signedOut:
          self.state = nil
          self.phase = self.restartingOnboarding ? .splash : .signIn
          self.restartingOnboarding = false
        default: break
        }
      }
    }
  }

  /// Sunucudaki duruma göre doğru ekrana yönlendirir.
  func refresh() async {
    do {
      let s = try await API.myState()
      // Kayıt tamamlanmadan kapatılan uygulama yeniden açılınca tanıtımdan başlar.
      if phase == .loading, s.profile == nil {
        restartingOnboarding = true
        await signOut()
        return
      }
      apply(s)
    } catch {
      if case .server(code: "not_authenticated") = AppError.from(error) {
        await signOut()
        phase = .signIn
        return
      }
      show(AppError.from(error).errorDescription)
      if phase == .loading { phase = .signIn }
    }
  }

  func apply(_ s: AppState) {
    state = s
    AdMeasurement.shared.update(config: s.config)
    MediaStore.shared.ownerPrefix = s.profile.map { $0.id.uuidString.lowercased() + "/" }
    if let id = s.profile?.id, identified != id {
      Store.shared.identify(id); identified = id; Telemetry.identify(id)
      Task { await Push.shared.signedInChanged(true) }
    }
    revision += 1
    guard let p = s.profile else { phase = .setup; return }
    if !lock.asked && lock.available {
      phase = .appLockOffer
      return
    }
    if p.homeCity == nil {
      if phase != .cityPick { phase = location.isDenied ? .cityPick : .location }
      return
    }
    if phase != .main { phase = .main }
  }

  func signOut() async {
    await Push.shared.signOut()
    Store.shared.reset()
    identified = nil
    Telemetry.reset()
    try? await Backend.client.auth.signOut()
  }

  func show(_ message: String?, action: String? = nil, perform: (() -> Void)? = nil) {
    guard let message else { return }
    toast = Toast(message: message, actionTitle: action, action: perform)
  }

  /// Kredili bir işlemi çalıştırır: bakiye yetmezse ödeme duvarını ilgili faydada açar.
  @discardableResult
  func spend(_ context: PaywallContext, _ body: () async throws -> AppState) async -> Bool {
    do {
      apply(try await body())
      return true
    } catch {
      let e = AppError.from(error)
      if e.code == "insufficient_credits" { paywall = context; await refreshQuietly() } else { show(e.errorDescription) }
      return false
    }
  }

  func openChat(with user: UUID) { chatRequest = user }

  /// Ekranı değiştirmeden durumu (bakiye, kota) tazeler.
  func refreshQuietly() async {
    if let s = try? await API.myState() { apply(s) }
  }

  /// Konum izni varsa şehri sunucuya bildirir. Şehir değişirse kare de yeni şehrin akışına taşınır (sunucuda).
  func updateCity(announce: Bool) async throws {
    let fix = try await location.currentCity()
    let s = try await API.setLocation(lat: fix.latitude, lon: fix.longitude, area: fix.area)
    let before = profile?.homeCity
    if before == nil, s.profile?.homeCity != nil { Telemetry.step(.city) }
    apply(s)
    if announce || (before != nil && before != s.profile?.homeCity), let c = s.profile?.homeCity {
      show("Şehrin \(c.name) olarak ayarlandı.")
    }
  }
}
