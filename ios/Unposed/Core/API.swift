import Foundation
import Supabase

/// Sunucu çağrıları. İstemci tablolara yazmaz; her yazma bir RPC'dir (supabase/migrations).
enum API {
  private static var db: SupabaseClient { Backend.client }

  static func myState() async throws -> AppState {
    try await call { try await db.rpc("my_state").execute().value }
  }

  /// Doğum tarihi "yyyy-MM-dd" (d28); tam yaşı sunucu hesaplar.
  static func completeOnboarding(name: String, birthDate: String, gender: Gender, inviteCode: String?) async throws -> AppState {
    struct P: Encodable { let p_name: String; let p_birth_date: String; let p_gender: String; let p_invite_code: String? }
    return try await call {
      try await db.rpc("complete_onboarding", params: P(p_name: name, p_birth_date: birthDate, p_gender: gender.rawValue,
                                                        p_invite_code: inviteCode)).execute().value
    }
  }

  static func setLocation(lat: Double, lon: Double, area: String?) async throws -> AppState {
    struct P: Encodable { let p_lat: Double; let p_lon: Double; let p_area: String? }
    return try await call { try await db.rpc("set_location", params: P(p_lat: lat, p_lon: lon, p_area: area)).execute().value }
  }

  static func createPhoto(id: UUID, clientCheck: [String: Double]) async throws -> AppState {
    struct P: Encodable { let p_photo_id: UUID; let p_client_check: [String: Double] }
    return try await call { try await db.rpc("create_photo", params: P(p_photo_id: id, p_client_check: clientCheck)).execute().value }
  }

  static func feed() async throws -> [FeedItem] {
    try await call { try await db.rpc("feed").execute().value }
  }

  static func recordViews(_ ids: [UUID], opened: Bool) async {
    struct P: Encodable { let p_photo_ids: [UUID]; let p_opened: Bool }
    _ = try? await db.rpc("record_views", params: P(p_photo_ids: ids, p_opened: opened)).execute()
  }

  static func like(_ photo: UUID, on: Bool) async throws -> LikeResult {
    struct P: Encodable { let p_photo_id: UUID }
    return try await call { try await db.rpc(on ? "like_photo" : "unlike_photo", params: P(p_photo_id: photo)).execute().value }
  }

  static func reach() async throws -> Reach {
    try await call { try await db.rpc("my_reach").execute().value }
  }

  static func conversations() async throws -> [ConversationSummary] {
    try await call { try await db.rpc("my_conversations").execute().value }
  }

  static func block(_ user: UUID) async throws {
    struct P: Encodable { let p_user: UUID }
    try await call { _ = try await db.rpc("block_user", params: P(p_user: user)).execute() }
  }

  static func report(_ photo: UUID, reason: ReportReason) async throws {
    struct P: Encodable { let p_photo_id: UUID; let p_reason: String }
    try await call { _ = try await db.rpc("report_photo", params: P(p_photo_id: photo, p_reason: reason.rawValue)).execute() }
  }

  // MARK: Sohbet

  static func openChat(_ other: UUID) async throws -> ChatInfo {
    struct P: Encodable { let p_other: UUID }
    return try await call { try await db.rpc("open_chat", params: P(p_other: other)).execute().value }
  }

  static func messages(_ conversation: UUID) async throws -> [ChatMessage] {
    struct P: Encodable { let p_conversation: UUID }
    return try await call { try await db.rpc("chat_messages", params: P(p_conversation: conversation)).execute().value }
  }

  static func send(id: UUID, to other: UUID, body: String?, withMedia: Bool) async throws -> SendResult {
    struct P: Encodable { let p_message_id: UUID; let p_other: UUID; let p_body: String?; let p_with_media: Bool }
    return try await call {
      try await db.rpc("send_message", params: P(p_message_id: id, p_other: other, p_body: body, p_with_media: withMedia)).execute().value
    }
  }

  /// Sohbet fotoğrafı: {uid}/m_{mesaj}.jpg
  static func uploadChatPhoto(message: UUID, user: UUID, data: Data) async throws -> String {
    let path = "\(user.uuidString.lowercased())/m_\(message.uuidString.lowercased()).jpg"
    let opts = FileOptions(cacheControl: "86400", contentType: "image/jpeg", upsert: false)
    try await call { _ = try await db.storage.from("photos").upload(path, data: data, options: opts) }
    return path
  }

  static func reportUser(_ user: UUID, reason: ReportReason, message: UUID? = nil) async throws {
    struct P: Encodable { let p_user: UUID; let p_reason: String; let p_message: UUID? }
    try await call { _ = try await db.rpc("report_user", params: P(p_user: user, p_reason: reason.rawValue, p_message: message)).execute() }
  }

  // MARK: Kredi ve haklar

  static func boost() async throws -> AppState { try await call { try await db.rpc("boost_photo").execute().value } }
  static func extendPhoto() async throws -> AppState { try await call { try await db.rpc("extend_photo").execute().value } }

  static func setFilter(_ gender: String) async throws -> AppState {
    struct P: Encodable { let p_gender: String }
    return try await call { try await db.rpc("set_feed_filter", params: P(p_gender: gender)).execute().value }
  }

  static func setFeedCity(_ id: Int) async throws -> AppState {
    struct P: Encodable { let p_city_id: Int }
    return try await call { try await db.rpc("set_feed_city", params: P(p_city_id: id)).execute().value }
  }

  /// Kayıtta bir kez: konumdan il bulunamazsa elle seçilen ev şehri (d27). İl kayıtlıysa sunucu reddeder.
  static func setHomeCity(_ id: Int) async throws -> AppState {
    struct P: Encodable { let p_city_id: Int }
    return try await call { try await db.rpc("set_home_city", params: P(p_city_id: id)).execute().value }
  }

  // MARK: Davet
  struct Referrals: Decodable {
    struct Rules: Decodable {
      let referrer: Int; let referee: Int; let purchaseBonus: Int; let purchaseDays: Int; let delayHours: Int
      enum CodingKeys: String, CodingKey {
        case referrer, referee; case purchaseBonus = "purchase_bonus", purchaseDays = "purchase_days", delayHours = "delay_hours"
      }
    }
    struct Person: Decodable, Identifiable {
      /// Aranızda engel varsa ad gelmez (hidden).
      let id = UUID()
      let name: String?; let hidden: Bool?; let joined: Bool; let bonusUntil: Date?
      enum CodingKeys: String, CodingKey { case name, hidden, joined; case bonusUntil = "bonus_until" }
    }
    let code: String; let rules: Rules; let invited: Int; let joined: Int; let earned: Int; let pending: Int; let people: [Person]
  }
  static func myReferrals() async throws -> Referrals {
    try await call { try await db.rpc("my_referrals").execute().value }
  }

  // MARK: Bildirimler
  static func registerPush(token: String, env: String) async throws {
    struct P: Encodable { let p_token: String; let p_platform = "ios"; let p_env: String }
    try await call { try await db.rpc("register_push", params: P(p_token: token, p_env: env)).execute() }
  }
  /// Reklam ölçümü rıza kaydı (ispat için; her verme ve geri almada bir satır).
  static func recordAdConsent(granted: Bool, version: String) async throws {
    struct P: Encodable { let p_platform = "ios"; let p_granted: Bool; let p_text_version: String }
    try await call { try await db.rpc("record_ad_consent", params: P(p_granted: granted, p_text_version: version)).execute() }
  }
  static func unregisterPush(token: String) async throws {
    struct P: Encodable { let p_token: String }
    try await call { try await db.rpc("unregister_push", params: P(p_token: token)).execute() }
  }
  struct PushPrefs: Codable, Equatable { var messages: Bool; var likes: Bool; var matches: Bool }
  static func pushPrefs() async throws -> PushPrefs {
    try await call { try await db.rpc("my_push_prefs").execute().value }
  }
  static func setPushPrefs(_ p: PushPrefs) async throws -> PushPrefs {
    struct P: Encodable { let p_messages: Bool; let p_likes: Bool; let p_matches: Bool }
    return try await call {
      try await db.rpc("set_push_prefs", params: P(p_messages: p.messages, p_likes: p.likes, p_matches: p.matches)).execute().value
    }
  }

  static func cities() async throws -> [City] {
    try await call { try await db.from("cities").select("id,name").order("name").execute().value }
  }

  #if DEBUG
  /// Yalnız hata ayıklama derlemesi: mağazasız deneme satın alması (sunucuda dev_purchases yalnız yerelde açık).
  static func devPurchase(_ product: String) async throws -> PurchaseResult {
    struct P: Encodable { let p_product: String }
    return try await call { try await db.rpc("dev_purchase", params: P(p_product: product)).execute().value }
  }
  #endif


  // MARK: Kare

  static func setCaption(mood: Mood?, note: String?) async throws -> AppState {
    struct P: Encodable { let p_mood: String?; let p_note: String? }
    return try await call { try await db.rpc("set_photo_caption", params: P(p_mood: mood?.rawValue, p_note: note)).execute().value }
  }

  static func deletePhoto() async throws -> AppState { try await call { try await db.rpc("delete_photo").execute().value } }

  // MARK: Hesap

  static func blocks() async throws -> [BlockedUser] { try await call { try await db.rpc("my_blocks").execute().value } }

  static func unblock(_ user: UUID) async throws {
    struct P: Encodable { let p_user: UUID }
    try await call { _ = try await db.rpc("unblock_user", params: P(p_user: user)).execute() }
  }

  /// Apple belirtecini iptal eder (edge function: apple-revoke). Başarısızlık hesap silmeyi durdurmaz;
  /// sistem günlüğüne ve kullanım analitiğine (error_shown, apple_revoke_failed) düşer ki fark edilsin.
  static func revokeApple(code: String) async {
    struct B: Encodable { let code: String }
    do { try await db.functions.invoke("apple-revoke", options: .init(body: B(code: code))) } catch {
      let detail: String
      if case let FunctionsError.httpError(status, _) = error { detail = "http \(status)" } else { detail = "network" }
      Log.auth.error("apple-revoke failed: \(detail, privacy: .public)")
      Telemetry.errorShown("apple_revoke_failed", screen: "delete_account")
    }
  }

  static func deleteAccount() async throws { try await call { _ = try await db.rpc("delete_account").execute() } }

  /// Kendi klasörüne iki dosya yükler: {uid}/{id}.jpg ve {uid}/{id}_t.jpg
  static func uploadPhoto(id: UUID, user: UUID, full: Data, thumb: Data) async throws {
    let bucket = db.storage.from("photos")
    let opts = FileOptions(cacheControl: "86400", contentType: "image/jpeg", upsert: false)
    try await call {
      try await bucket.upload("\(user.uuidString.lowercased())/\(id.uuidString.lowercased()).jpg", data: full, options: opts)
      try await bucket.upload("\(user.uuidString.lowercased())/\(id.uuidString.lowercased())_t.jpg", data: thumb, options: opts)
    }
  }

  private static func call<T>(_ body: () async throws -> T) async throws -> T {
    do { return try await body() } catch { throw AppError.from(error) }
  }
}
