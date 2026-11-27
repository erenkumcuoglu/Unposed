import Foundation
import Supabase

/// Supabase istemcisi. Adres ve anahtar derleme yapılandırmasından (Config/*.xcconfig → Info.plist) gelir.
enum Backend {
  static let configured: Bool = url != nil && !(key ?? "").isEmpty

  static let client: SupabaseClient = {
    guard let url, let key, !key.isEmpty else {
      // Yayın yapılandırması henüz boş; RootView yapılandırma hatasını gösterir, bu istemci kullanılmaz.
      return SupabaseClient(supabaseURL: URL(string: "http://127.0.0.1:1")!, supabaseKey: "unconfigured")
    }
    return SupabaseClient(
      supabaseURL: url,
      supabaseKey: key,
      options: SupabaseClientOptions(auth: .init(emitLocalSessionAsInitialSession: true))
    )
  }()

  private static var url: URL? {
    guard let s = Bundle.main.object(forInfoDictionaryKey: "UnposedSupabaseURL") as? String, !s.isEmpty else { return nil }
    return URL(string: s)
  }

  private static var key: String? {
    Bundle.main.object(forInfoDictionaryKey: "UnposedSupabaseKey") as? String
  }
}

/// Sunucu RPC'lerinin döndürdüğü hata kodlarını kullanıcı metnine çevirir.
enum AppError: LocalizedError {
  case server(code: String)
  case message(String)

  static func from(_ error: Error) -> AppError {
    if let e = error as? AppError { return e }
    if let e = error as? PostgrestError { return .server(code: e.message) }
    return .message("Bağlantı kurulamadı. Biraz sonra yeniden dene.")
  }

  var errorDescription: String? {
    switch self {
    case .message(let m): return m
    case .server(let code):
      switch code {
      case "underage": return "Unposed yalnızca 18 yaş ve üzeri içindir."
      case "invalid_name": return "Adını yaz; profilinde bu görünecek."
      case "invalid_birth_year": return "Doğum yılını dört haneli yaz, örneğin 2001."
      case "invalid_gender": return "Cinsiyet seçeneklerinden birine dokun."
      case "invalid_invite": return "Bu davet kodu geçerli değil."
      case "outside_service_area": return "Unposed şimdilik yalnızca Türkiye'de."
      case "need_photo": return "Beğenmek için önce bir kare paylaş."
      case "photo_unavailable": return "Bu kare artık yayında değil."
      case "account_inactive": return "Hesabın şu an kullanılamıyor."
      case "upload_missing": return "Kare yüklenemedi. Yeniden dene."
      default: return "Bir şeyler ters gitti. Yeniden dene."
      }
    }
  }
}
