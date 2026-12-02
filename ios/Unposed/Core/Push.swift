import SwiftUI
import UIKit
import UserNotifications

/// Bildirimler (Eren onayı k18): doğrudan APNs. Belirteç sunucuya (register_push) gider; gönderimi sunucu yapar
/// (supabase/functions/push-send). Olaylar: yeni mesaj, beğeni, eşleşme. Metinde isim ve içerik yok.
/// İzin ilk kare paylaşıldıktan sonra sorulur; Profil → Bildirimler'den de açılır.
@MainActor
@Observable
final class Push: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Push()

  private(set) var status: UNAuthorizationStatus = .notDetermined
  private var token: String?
  private var signedIn = false
  /// Bildirime dokununca: ("message"|"match", karşı tarafın kimliği) ya da ("like", nil).
  var onOpen: ((String, UUID?) -> Void)?
  private var pendingOpen: (String, UUID?)?

  #if DEBUG
  private let env = "sandbox"
  #else
  private let env = "production"
  #endif

  func refreshStatus() async {
    status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
  }

  /// Oturum açıldığında: izin varsa belirteci yeniler.
  func signedInChanged(_ value: Bool) async {
    signedIn = value
    await refreshStatus()
    if value, [.authorized, .provisional, .ephemeral].contains(status) {
      UIApplication.shared.registerForRemoteNotifications()
    }
  }

  /// İlk kareden sonra bir kez sorulur; daha önce sorulduysa bir şey yapmaz.
  func askIfNeeded() async {
    await refreshStatus()
    guard status == .notDetermined else { return }
    await request()
  }

  /// İzin ister; verildiyse cihazı kaydeder.
  @discardableResult
  func request() async -> Bool {
    let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    await refreshStatus()
    if ok { UIApplication.shared.registerForRemoteNotifications() }
    return ok
  }

  func didRegister(_ data: Data) {
    let hex = data.map { String(format: "%02x", $0) }.joined()
    token = hex
    guard signedIn else { return }
    Task { try? await API.registerPush(token: hex, env: env) }
  }

  /// Çıkışta bu cihaz bildirim almaz.
  func signOut() async {
    signedIn = false
    if let token { try? await API.unregisterPush(token: token) }
  }

  func deliverPending() {
    if let p = pendingOpen, let onOpen { pendingOpen = nil; onOpen(p.0, p.1) }
  }

  // MARK: UNUserNotificationCenterDelegate

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
    async -> UNNotificationPresentationOptions { [.banner, .sound] }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    let info = response.notification.request.content.userInfo
    let kind = info["kind"] as? String ?? ""
    let ref = (info["ref"] as? String).flatMap(UUID.init(uuidString:))
    await MainActor.run {
      if let onOpen { onOpen(kind, ref) } else { pendingOpen = (kind, ref) }
    }
  }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    UNUserNotificationCenter.current().delegate = Push.shared
    return true
  }
  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Task { @MainActor in Push.shared.didRegister(deviceToken) }
  }
  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}
}
