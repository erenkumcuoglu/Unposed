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
  /// İstek iptal edildi (ekran kapandı, yerine yenisi geldi): kullanıcıya gösterilmez.
  case cancelled

  var code: String? { if case .server(let c) = self { c } else { nil } }

  static func from(_ error: Error) -> AppError {
    if let e = error as? AppError { return e }
    if let e = error as? PostgrestError { return .server(code: e.message) }
    if error is CancellationError || (error as? URLError)?.code == .cancelled { return .cancelled }
    #if DEBUG
    print("AppError:", error)
    #endif
    // Giriş sunucusunun hatası ağ hatasıyla karışmasın: neden ve kod ekranda görünür (inceleme ve destek için).
    if let e = error as? AuthError {
      let code = e.errorCode.rawValue
      switch code {
      case "provider_disabled":
        return .message("Bu giriş yöntemi şu an kapalı. Biraz sonra yeniden dene. (kod: \(code))")
      case "anonymous_provider_disabled", "signup_disabled", "user_banned":
        return .message("Giriş şu an yapılamıyor. (kod: \(code))")
      default:
        if case .api(_, _, _, let response) = e {
          return .message("Giriş tamamlanamadı. (kod: \(code == "unknown" ? "http \(response.statusCode)" : code))")
        }
        return .message("Giriş tamamlanamadı. (kod: \(code))")
      }
    }
    if let u = error as? URLError {
      return .message("Bağlantı kurulamadı. İnternet bağlantını kontrol edip yeniden dene. (kod: ağ \(u.code.rawValue))")
    }
    return .message("Bağlantı kurulamadı. Biraz sonra yeniden dene.")
  }

  var errorDescription: String? {
    switch self {
    case .message(let m): return m
    case .cancelled: return nil
    case .server(let code):
      switch code {
      case "underage": return "Unposed yalnızca 18 yaş ve üzeri içindir."
      case "invalid_name": return "Adını yaz; profilinde bu görünecek."
      case "invalid_name_digits": return NameDigits.message
      case "invalid_birth_date", "invalid_birth_year": return "Doğum tarihini gün, ay ve yıl olarak yaz; örneğin 07 03 2001."
      case "invalid_gender": return "Cinsiyet seçeneklerinden birine dokun."
      case "invalid_invite": return "Bu davet kodu geçerli değil."
      case "outside_service_area": return "Unposed şimdilik yalnızca Türkiye'de."
      case "need_photo": return "Yeni biriyle etkileşmek için önce bir kare paylaş."
      case "photo_unavailable": return "Bu kare artık yayında değil."
      case "account_inactive": return "Hesabın şu an kullanılamıyor."
      case "account_banned": return "Bu hesapla Unposed kullanılamıyor."
      case "home_city_locked": return "Şehrin zaten kayıtlı; sonradan değiştirilemez."
      case "invalid_city": return "Bu şehir listede yok."
      case "manual_city_disabled": return "Şehri elle seçmek şu an kapalı. Konumunu kullanarak devam et."
      case "upload_missing": return "Kare yüklenemedi. Yeniden dene."
      case "note_contact": return ContactFilter.message
      case "caption_locked": return "Bu karenin notu zaten yazıldı."
      case "note_too_long": return "Not en fazla 140 karakter olabilir."
      case "insufficient_credits": return "Bunun için yeterli kredin yok."
      case "awaiting_reply": return "Yanıt gelene kadar tek mesaj hakkın var."
      case "no_media_first": return "Eşleşmeden atılan ilk mesajda fotoğraf gönderilemez."
      case "user_unavailable", "conversation_unavailable": return "Bu kişiyle artık yazışamazsın."
      case "message_too_long": return "Mesaj en fazla 400 karakter olabilir."
      case "not_available": return "Satın alma şu an kullanılamıyor."
      case "unknown_product": return "Bu paket artık satışta değil."
      default: return "Bir şeyler ters gitti. Yeniden dene."
      }
    }
  }
}
