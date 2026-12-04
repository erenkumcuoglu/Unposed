import Foundation

/// Uygulama dışı adresler ve anahtarlar. Tek kaynak: Config/Shared.xcconfig (→ Info.plist). Kodda sabit adres yok.
enum AppInfo {
  private static func value(_ key: String) -> String? {
    guard let s = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
    let t = s.trimmingCharacters(in: .whitespaces)
    return t.isEmpty || t.hasPrefix("$(") ? nil : t
  }

  /// Web sitesi kökü (alan adı değişebilir).
  static var webRoot: URL { URL(string: value("UnposedWebRoot") ?? "https://unposed.omegadijital.com")! }
  static var supportEmail: String? { value("UnposedSupportEmail") }
  static var googleClientID: String? { value("UnposedGoogleClientID") }
  static var revenueCatKey: String? { value("UnposedRevenueCatKey") }
  static var analyticsURL: URL? { value("UnposedAnalyticsURL").flatMap(URL.init(string:)) }
  static var analyticsKey: String? { value("UnposedAnalyticsKey") }
  // Reklam ölçümü (Meta, TikTok): boşsa SDK hiç başlatılmaz (Core/AdMeasurement.swift).
  static var metaAppID: String? { value("FacebookAppID") }
  static var metaClientToken: String? { value("FacebookClientToken") }
  static var tiktokAppID: String? { value("UnposedTikTokAppID") }
  static var tiktokAccessToken: String? { value("UnposedTikTokAccessToken") }

  static func web(_ path: String) -> URL { webRoot.appending(path: path) }

  // Hukuki metinler ve kurallar (web/ altındaki sayfalar).
  static var terms: URL { web("sartlar/") }
  static var privacy: URL { web("gizlilik/") }
  static var kvkk: URL { web("kvkk/") }
  static var community: URL { web("topluluk-kurallari/") }
  static func invite(_ code: String) -> URL { web("d/\(code)") }

  /// Bildirimler: doğrudan APNs (k18, 2026-12-02).
  static let pushEnabled = true
}
