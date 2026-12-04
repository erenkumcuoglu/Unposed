import Foundation
import OmegaAnalytics
import os

/// Sistem günlüğü (Console.app; kişisel veri yazılmaz).
enum Log {
  static let auth = Logger(subsystem: "social.revolutions.unposed", category: "auth")
  static let ads = Logger(subsystem: "social.revolutions.unposed", category: "ads")
}

/// Kullanım analitiği (OmegaAnalytics → CMS ingest; cms/docs/ingest-sozlesmesi.md). Üçüncü taraf yok.
/// Olay adları ve props CMS kayıt defteriyle ve Android'le aynı (ortak not: android-analitik.md); yeni olay yok.
/// Beğeni, eşleşme ve mesaj olay olarak gitmez: sunucunun gece özetinde (kpi-nightly).
/// ANALYTICS_URL ya da ANALYTICS_KEY boşsa hiçbir şey toplanmaz.
enum Telemetry {
  private static let started = "unposed.onboarding.startedAt"

  static func configure() {
    guard let url = AppInfo.analyticsURL, let key = AppInfo.analyticsKey else { return }
    #if DEBUG
    Analytics.configure(app: "unposed", endpoint: url, key: key, env: .dev)
    #else
    Analytics.configure(app: "unposed", endpoint: url, key: key, env: .prod)
    #endif
  }

  static func identify(_ userID: UUID) { Analytics.identify(userID: userID.uuidString.lowercased()) }
  static func reset() { Analytics.reset() }

  // Kayıt adımları: 1 intro, 2 sign_in, 3 profile, 4 app_lock, 5 city.
  enum Step: Int { case intro = 1, signIn, profile, appLock, city
    var name: String { ["intro", "sign_in", "profile", "app_lock", "city"][rawValue - 1] }
  }

  static func step(_ s: Step) {
    if s == .intro || s == .signIn, UserDefaults.standard.object(forKey: started) == nil {
      UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: started)
    }
    Analytics.track("onboarding_step_completed", ["step": .int(s.rawValue), "step_name": .string(s.name)])
    if s == .city, let t = UserDefaults.standard.object(forKey: started) as? Double {
      Analytics.track("onboarding_completed", ["duration_sec": .int(Int(Date().timeIntervalSince1970 - t))])
      UserDefaults.standard.removeObject(forKey: started)
    }
  }

  static func paywallViewed(_ placement: String) {
    Analytics.track("paywall_viewed", ["placement": .string(placement), "variant": "a"])
  }
  static func purchaseStarted(_ productID: String, placement: String) {
    Analytics.track("purchase_started", ["product_id": .string(productID), "placement": .string(placement)])
  }
  static func purchaseCompleted(_ productID: String, price: Double, currency: String) {
    Analytics.track("purchase_completed", ["product_id": .string(productID), "price": .double(price), "currency": .string(currency), "is_trial": false])
  }
  static func photoPosted() { Analytics.track("core_action_completed", ["action": "photo_posted"]) }
  static func inviteShared() { Analytics.track("share_tapped", ["content_type": "invite"]) }
  /// Kullanıcıya yansımayan ama izlenmesi gereken hatalar (ör. Apple belirteç iptali).
  static func errorShown(_ code: String, screen: String) {
    Analytics.track("error_shown", ["error_code": .string(code), "screen": .string(screen)])
  }
}
