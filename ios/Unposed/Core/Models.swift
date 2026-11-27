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

  enum CodingKeys: String, CodingKey {
    case id, path, boosted
    case thumbPath = "thumb_path", createdAt = "created_at", expiresAt = "expires_at", likeCount = "like_count"
  }
}

/// Uzaktan ayarlanabilir sayılar (public.app_config). Kodda sabit bedel yok; değerler sunucudan gelir.
struct RemoteConfig: Codable, Equatable {
  private let values: [String: Double]
  init(values: [String: Double] = [:]) { self.values = values }
  init(from decoder: Decoder) throws { values = try decoder.singleValueContainer().decode([String: Double].self) }
  func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(values) }
  func int(_ key: String) -> Int? { values[key].map { Int($0) } }
  var photoLifetime: TimeInterval { Double(int("photo_lifetime_hours") ?? 24) * 3600 }
}

struct AppState: Codable, Equatable {
  let profile: Profile?
  let activePhoto: ActivePhoto?
  let balance: Int
  let config: RemoteConfig

  enum CodingKeys: String, CodingKey { case profile, balance, config; case activePhoto = "active_photo" }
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

  var id: UUID { photoId }

  enum CodingKeys: String, CodingKey {
    case age, boosted, path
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

struct ConversationSummary: Codable, Identifiable {
  let id: UUID
  let otherId: UUID
  let displayName: String
  let age: Int
  let thumbPath: String?
  let expiresAt: Date
  let lastMessage: String?
  enum CodingKeys: String, CodingKey {
    case id, age
    case otherId = "other_id", displayName = "display_name", thumbPath = "thumb_path"
    case expiresAt = "expires_at", lastMessage = "last_message"
  }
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
