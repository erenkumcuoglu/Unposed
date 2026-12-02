import Foundation

struct City: Codable, Hashable { let id: Int; let name: String }

struct Profile: Codable, Equatable {
  let id: UUID
  let displayName: String
  let age: Int
  let gender: String
  let homeCity: City?
  let feedCity: City?
  let inviteCode: String
  let status: String

  enum CodingKeys: String, CodingKey {
    case id, age, gender, status
    case displayName = "display_name", homeCity = "home_city", feedCity = "feed_city", inviteCode = "invite_code"
  }
}

struct ActivePhoto: Codable, Equatable {
  let id: UUID
  let path: String
  let thumbPath: String
  let createdAt: Date
  let expiresAt: Date
  let likeCount: Int
  let boosted: Bool
  let boostedUntil: Date?
  let mood: String?
  let note: String?
  let captionLocked: Bool?

  enum CodingKeys: String, CodingKey {
    case id, path, boosted, mood, note
    case thumbPath = "thumb_path", createdAt = "created_at", expiresAt = "expires_at", likeCount = "like_count"
    case boostedUntil = "boosted_until", captionLocked = "caption_locked"
  }
}

/// Sunucudan gelen serbest JSON değeri (app_config).
enum JSONValue: Codable, Equatable {
  case number(Double), string(String), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if c.decodeNil() { self = .null }
    else if let b = try? c.decode(Bool.self) { self = .bool(b) }
    else if let n = try? c.decode(Double.self) { self = .number(n) }
    else if let s = try? c.decode(String.self) { self = .string(s) }
    else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
    else { self = .object(try c.decode([String: JSONValue].self)) }
  }
  func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    switch self {
    case .number(let n): try c.encode(n)
    case .string(let s): try c.encode(s)
    case .bool(let b): try c.encode(b)
    case .array(let a): try c.encode(a)
    case .object(let o): try c.encode(o)
    case .null: try c.encodeNil()
    }
  }
  var double: Double? {
    switch self { case .number(let n): n; case .string(let s): Double(s); default: nil }
  }
  var string: String? { if case .string(let s) = self { s } else { nil } }
  var bool: Bool? {
    switch self { case .bool(let b): b; case .string(let s): s == "true"; default: nil }
  }
  subscript(key: String) -> JSONValue? { if case .object(let o) = self { o[key] } else { nil } }
  var array: [JSONValue] { if case .array(let a) = self { a } else { [] } }
}

/// Kredi paketi (app_config.credit_packs). Gerçek fiyat mağazadan gelir.
struct CreditPack: Identifiable, Equatable {
  let productId: String
  let credits: Int
  let examplePrice: String?
  let featured: Bool
  var id: String { productId }
}

/// Uzaktan ayarlanabilir sayılar (public.app_config). Kodda sabit bedel yok; değerler sunucudan gelir.
struct RemoteConfig: Codable, Equatable {
  private let values: [String: JSONValue]
  init(values: [String: JSONValue] = [:]) { self.values = values }
  init(from decoder: Decoder) throws { values = try decoder.singleValueContainer().decode([String: JSONValue].self) }
  func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(values) }
  func int(_ key: String) -> Int? { values[key]?.double.map { Int($0) } }
  func bool(_ key: String) -> Bool { values[key]?.bool ?? false }
  func string(_ key: String) -> String? { values[key]?.string.flatMap { $0.isEmpty ? nil : $0 } }
  var photoLifetime: TimeInterval { Double(int("photo_lifetime_hours") ?? 24) * 3600 }
  var devPurchases: Bool { bool("dev_purchases") }
  var packs: [CreditPack] {
    (values["credit_packs"]?.array ?? []).compactMap { p in
      guard let id = p["product_id"]?.string, let c = p["credits"]?.double else { return nil }
      return CreditPack(productId: id, credits: Int(c), examplePrice: p["example_price"]?.string, featured: p["featured"]?.bool ?? false)
    }
  }
  /// Bedel; sunucuda değer yoksa gösterim için "?" yerine nil döner.
  func cost(_ key: String) -> Int { int(key) ?? 0 }
}

struct FeedFilter: Codable, Equatable {
  let gender: String
  let until: Date
}

struct AppState: Codable, Equatable {
  let profile: Profile?
  let activePhoto: ActivePhoto?
  let balance: Int
  let freeMessagesLeft: Int?
  let freeCityChangeLeft: Bool?
  let filter: FeedFilter?
  let unread: Int?
  let config: RemoteConfig

  enum CodingKeys: String, CodingKey {
    case profile, balance, config, filter, unread
    case activePhoto = "active_photo", freeMessagesLeft = "free_messages_left", freeCityChangeLeft = "free_city_change_left"
  }
}

struct FeedItem: Codable, Identifiable, Hashable {
  let photoId: UUID
  let userId: UUID
  let displayName: String
  let age: Int
  let cityName: String
  var likeCount: Int
  var likedByMe: Bool
  let isMine: Bool
  var isMatch: Bool
  let boosted: Bool
  let createdAt: Date
  let expiresAt: Date
  let path: String
  let thumbPath: String
  var mood: String? = nil
  var note: String? = nil

  var id: UUID { photoId }

  enum CodingKeys: String, CodingKey {
    case age, boosted, path, mood, note
    case photoId = "photo_id", userId = "user_id", displayName = "display_name", cityName = "city_name"
    case likeCount = "like_count", likedByMe = "liked_by_me", isMine = "is_mine", isMatch = "is_match"
    case createdAt = "created_at", expiresAt = "expires_at", thumbPath = "thumb_path"
  }
}

struct LikeResult: Codable {
  let liked: Bool
  let likeCount: Int
  let matched: Bool
  let conversationId: UUID?
  enum CodingKeys: String, CodingKey { case liked, matched; case likeCount = "like_count", conversationId = "conversation_id" }
}

struct Reach: Codable {
  struct Stats: Codable {
    let id: UUID; let path: String; let thumbPath: String; let expiresAt: Date
    let seen: Int; let opened: Int; let likes: Int
    enum CodingKeys: String, CodingKey { case id, path, seen, opened, likes; case thumbPath = "thumb_path", expiresAt = "expires_at" }
  }
  struct Liker: Codable, Identifiable {
    struct Photo: Codable {
      let id: UUID; let path: String; let thumbPath: String; let expiresAt: Date; let likeCount: Int; let cityName: String
      enum CodingKeys: String, CodingKey { case id, path; case thumbPath = "thumb_path", expiresAt = "expires_at", likeCount = "like_count", cityName = "city_name" }
    }
    let userId: UUID; let displayName: String; let age: Int; let photo: Photo?
    var id: UUID { userId }
    enum CodingKeys: String, CodingKey { case age, photo; case userId = "user_id", displayName = "display_name" }
  }
  let photo: Stats?
  let likers: [Liker]
}

struct ConversationSummary: Codable, Identifiable, Equatable {
  let id: UUID
  let otherId: UUID
  let displayName: String
  let age: Int
  let thumbPath: String?
  let expiresAt: Date
  let lastMessage: String?
  let lastMine: Bool?
  let unread: Int
  let origin: String
  let awaitingReply: Bool
  let incomingRequest: Bool
  enum CodingKeys: String, CodingKey {
    case id, age, unread, origin
    case otherId = "other_id", displayName = "display_name", thumbPath = "thumb_path"
    case expiresAt = "expires_at", lastMessage = "last_message", lastMine = "last_mine"
    case awaitingReply = "awaiting_reply", incomingRequest = "incoming_request"
  }
}

/// Sohbet başlığı ve durumu (open_chat).
struct ChatInfo: Codable, Equatable {
  let conversationId: UUID?
  let otherId: UUID
  let displayName: String
  let age: Int
  let thumbPath: String?
  let origin: String?
  let expiresAt: Date?
  let awaitingReply: Bool
  let incomingRequest: Bool
  let hasPhoto: Bool
  enum CodingKeys: String, CodingKey {
    case age, origin
    case conversationId = "conversation_id", otherId = "other_id", displayName = "display_name", thumbPath = "thumb_path"
    case expiresAt = "expires_at", awaitingReply = "awaiting_reply", incomingRequest = "incoming_request", hasPhoto = "has_photo"
  }
  var isOpen: Bool { conversationId != nil }
  var isMatch: Bool { origin == "match" }
}

struct ChatMessage: Codable, Identifiable, Equatable {
  let id: UUID
  let mine: Bool
  let body: String?
  let mediaPath: String?
  let createdAt: Date
  var pending = false
  enum CodingKeys: String, CodingKey { case id, mine, body; case mediaPath = "media_path", createdAt = "created_at" }
}

struct SendResult: Codable {
  let messageId: UUID
  let conversationId: UUID
  let charged: String
  let state: AppState
  enum CodingKeys: String, CodingKey { case charged, state; case messageId = "message_id", conversationId = "conversation_id" }
}

struct PurchaseResult: Codable { let credits: Int; let state: AppState }

struct BlockedUser: Codable, Identifiable {
  let userId: UUID
  let displayName: String
  var id: UUID { userId }
  enum CodingKeys: String, CodingKey { case userId = "user_id", displayName = "display_name" }
}

enum Gender: String, CaseIterable, Codable {
  case k, e, x
  var label: String {
    switch self { case .k: "Kadın"; case .e: "Erkek"; case .x: "Belirtmiyorum" }
  }
}

enum ReportReason: String, CaseIterable {
  case nsfw, minor, irrelevant, harassment, fake
  var label: String {
    switch self {
    case .nsfw: "Müstehcen içerik"
    case .minor: "18 yaşından küçük görünüyor"
    case .irrelevant: "Boş ya da alakasız kare"
    case .harassment: "Taciz ya da tehdit"
    case .fake: "Sahte hesap ya da dolandırıcılık"
    }
  }
}

/// Karedeki duygu (sunucudaki sabit listeyle aynı: photos.mood).
enum Mood: String, CaseIterable, Identifiable {
  case iyi, sakin, uykulu, heyecanli, dusunceli, huzunlu, flortoz, eriyor
  var id: String { rawValue }
  var emoji: String {
    switch self {
    case .iyi: "😊"; case .sakin: "😌"; case .uykulu: "😴"; case .heyecanli: "🤩"
    case .dusunceli: "🤔"; case .huzunlu: "🥲"; case .flortoz: "😏"; case .eriyor: "🫠"
    }
  }
  var label: String {
    switch self {
    case .iyi: "iyi"; case .sakin: "sakin"; case .uykulu: "uykulu"; case .heyecanli: "heyecanlı"
    case .dusunceli: "düşünceli"; case .huzunlu: "hüzünlü"; case .flortoz: "flörtöz"; case .eriyor: "eriyor"
    }
  }
}
