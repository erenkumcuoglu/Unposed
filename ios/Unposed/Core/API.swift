import Foundation
import Supabase

/// Sunucu çağrıları. İstemci tablolara yazmaz; her yazma bir RPC'dir (supabase/migrations).
enum API {
  private static var db: SupabaseClient { Backend.client }

  static func myState() async throws -> AppState {
    try await call { try await db.rpc("my_state").execute().value }
  }

  static func completeOnboarding(name: String, birthYear: Int, gender: Gender, inviteCode: String?) async throws -> AppState {
    struct P: Encodable { let p_name: String; let p_birth_year: Int; let p_gender: String; let p_invite_code: String? }
    return try await call {
      try await db.rpc("complete_onboarding", params: P(p_name: name, p_birth_year: birthYear, p_gender: gender.rawValue,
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
