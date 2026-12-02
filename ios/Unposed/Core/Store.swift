import Foundation
import Observation
import RevenueCat

/// Kredi paketi satın alma (#18): RevenueCat (StoreKit 2). Ürün kimlikleri sunucudaki app_config.credit_packs'ten.
/// Krediyi istemci yazmaz: RevenueCat satın almayı doğrular, web kancası (supabase/functions/revenuecat-webhook)
/// grant_purchase_from_store'u çağırır; uygulama bakiyeyi sunucudan okur. Anahtar boşken satış kapalıdır.
@MainActor
@Observable
final class Store {
  static let shared = Store()

  private(set) var products: [String: StoreProduct] = [:]
  private(set) var isConfigured = false
  private var identifiedAs: String?

  /// Oturum açan kullanıcıyla RevenueCat'i eşler: web kancasındaki app_user_id = Supabase kullanıcı kimliği.
  func identify(_ userID: UUID) {
    let id = userID.uuidString.lowercased()
    guard let key = AppInfo.revenueCatKey else { return }
    if !isConfigured {
      Purchases.logLevel = .warn
      Purchases.configure(with: Configuration.Builder(withAPIKey: key).with(appUserID: id).build())
      isConfigured = true
      identifiedAs = id
      return
    }
    guard identifiedAs != id else { return }
    identifiedAs = id
    Task { _ = try? await Purchases.shared.logIn(id) }
  }

  func reset() {
    guard isConfigured, identifiedAs != nil else { return }
    identifiedAs = nil
    Task { _ = try? await Purchases.shared.logOut() }
  }

  func load(_ ids: [String]) async {
    guard isConfigured, !ids.isEmpty else { return }
    let list = await Purchases.shared.products(ids)
    products = Dictionary(uniqueKeysWithValues: list.map { ($0.productIdentifier, $0) })
  }

  /// Satın alır. true: ödeme tamamlandı; false: kullanıcı vazgeçti.
  func buy(_ productID: String) async throws -> Bool {
    guard let product = products[productID] else { throw StoreError.unavailable }
    let result = try await Purchases.shared.purchase(product: product)
    return !result.userCancelled
  }

  enum StoreError: LocalizedError {
    case unavailable
    var errorDescription: String? { "Bu paket şu an satın alınamıyor." }
  }
}
