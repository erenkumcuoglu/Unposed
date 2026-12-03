import AuthenticationServices
import CryptoKit
import Foundation
import Supabase
import UIKit

/// Apple ve Google ile giriş (#6). İkisi de kimlik belirtecini (id token) Supabase'e verir: `signInWithIdToken`.
/// Anahtar ve kimlikler Config/*.xcconfig'ten gelir; boşken anlaşılır hata döner.
enum SocialAuthError: LocalizedError {
  case cancelled, notConfigured(String), failed(String, code: String? = nil)
  var errorDescription: String? {
    switch self {
    case .cancelled: nil
    case .notConfigured(let what): "\(what) ile giriş bu derlemede henüz ayarlanmadı."
    case .failed(let what, let code):
      "\(what) ile giriş tamamlanamadı. Yeniden dene." + (code.map { " (kod: \($0))" } ?? "")
    }
  }
}

@MainActor
enum SocialAuth {
  // MARK: Apple

  /// Apple ile giriş: nonce'un özeti Apple'a, kendisi Supabase'e gider (yeniden oynatma koruması).
  static func signInWithApple() async throws {
    let nonce = randomNonce()
    let result = try await AppleAuthorization.request(nonceHash: sha256(nonce))
    try await Backend.client.auth.signInWithIdToken(
      credentials: OpenIDConnectCredentials(provider: .apple, idToken: result.idToken, nonce: nonce))
  }

  /// Hesap silmede Apple belirtecini iptal etmek için taze bir yetki kodu (Apple şartı: hesap silinince belirteç iptal edilir).
  static func appleAuthorizationCode() async throws -> String {
    try await AppleAuthorization.request(nonceHash: sha256(randomNonce())).authorizationCode
  }

  static var isAppleUser: Bool {
    (Backend.client.auth.currentUser?.identities ?? []).contains { $0.provider == "apple" }
  }

  // MARK: Google

  /// Google ile giriş: sistem tarayıcı penceresi (ASWebAuthenticationSession) ve PKCE; SDK yok.
  /// iOS OAuth istemcisi gizli anahtar gerektirmez; geri dönüş şeması istemci kimliğinin ters çevrilmiş halidir.
  static func signInWithGoogle() async throws {
    guard let clientID = AppInfo.googleClientID else { throw SocialAuthError.notConfigured("Google") }
    let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
    let redirect = "\(scheme):/oauth2redirect"
    let verifier = randomNonce(length: 64)
    let challenge = base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
    let nonce = randomNonce()

    var auth = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    auth.queryItems = [
      .init(name: "client_id", value: clientID),
      .init(name: "redirect_uri", value: redirect),
      .init(name: "response_type", value: "code"),
      .init(name: "scope", value: "openid email"),
      .init(name: "code_challenge", value: challenge),
      .init(name: "code_challenge_method", value: "S256"),
      .init(name: "nonce", value: sha256(nonce)),
      .init(name: "prompt", value: "select_account"),
    ]
    let callback = try await WebAuthSession.start(url: auth.url!, scheme: scheme)
    guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
      .queryItems?.first(where: { $0.name == "code" })?.value else { throw SocialAuthError.failed("Google") }

    var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
    req.httpMethod = "POST"
    req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    req.httpBody = form([
      "code": code, "client_id": clientID, "redirect_uri": redirect,
      "grant_type": "authorization_code", "code_verifier": verifier,
    ])
    struct Token: Decodable { let id_token: String?; let access_token: String? }
    let (data, resp) = try await URLSession.shared.data(for: req)
    guard (resp as? HTTPURLResponse)?.statusCode == 200,
          let token = try? JSONDecoder().decode(Token.self, from: data), let id = token.id_token
    else { throw SocialAuthError.failed("Google") }
    try await Backend.client.auth.signInWithIdToken(
      credentials: OpenIDConnectCredentials(provider: .google, idToken: id, accessToken: token.access_token, nonce: nonce))
  }

  // MARK: Yardımcılar

  static func randomNonce(length: Int = 32) -> String {
    let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
    var bytes = [UInt8](repeating: 0, count: length)
    _ = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
    return String(bytes.map { chars[Int($0) % chars.count] })
  }

  static func sha256(_ s: String) -> String {
    SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  private static func base64url(_ d: Data) -> String {
    d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  private static func form(_ dict: [String: String]) -> Data {
    var c = URLComponents()
    c.queryItems = dict.map { URLQueryItem(name: $0.key, value: $0.value) }
    return Data((c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
  }
}

/// Apple'ın yetkilendirme penceresini async olarak sarar.
@MainActor
private final class AppleAuthorization: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
  struct Result { let idToken: String; let authorizationCode: String }
  private var continuation: CheckedContinuation<Result, Error>?
  private static var current: AppleAuthorization?

  static func request(nonceHash: String) async throws -> Result {
    let me = AppleAuthorization()
    current = me
    defer { current = nil }
    return try await withCheckedThrowingContinuation { c in
      me.continuation = c
      let request = ASAuthorizationAppleIDProvider().createRequest()
      request.requestedScopes = [] // ad ve e-posta istenmez; profil uygulama içinde girilir
      request.nonce = nonceHash
      let controller = ASAuthorizationController(authorizationRequests: [request])
      controller.delegate = me
      controller.presentationContextProvider = me
      controller.performRequests()
    }
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { keyWindow() }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
    guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential,
          let idToken = cred.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
          let code = cred.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) })
    else { continuation?.resume(throwing: SocialAuthError.failed("Apple")); continuation = nil; return }
    continuation?.resume(returning: Result(idToken: idToken, authorizationCode: code))
    continuation = nil
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
    let cancelled = (error as? ASAuthorizationError)?.code == .canceled
    let code = (error as? ASAuthorizationError).map { "apple \($0.code.rawValue)" } ?? "apple"
    continuation?.resume(throwing: cancelled ? SocialAuthError.cancelled : SocialAuthError.failed("Apple", code: code))
    continuation = nil
  }
}

/// ASWebAuthenticationSession'ı async olarak sarar.
@MainActor
private final class WebAuthSession: NSObject, ASWebAuthenticationPresentationContextProviding {
  private static var current: WebAuthSession?
  private var session: ASWebAuthenticationSession?

  static func start(url: URL, scheme: String) async throws -> URL {
    let me = WebAuthSession()
    current = me
    defer { current = nil }
    return try await withCheckedThrowingContinuation { c in
      let s = ASWebAuthenticationSession(url: url, callback: .customScheme(scheme)) { callback, error in
        if let callback { c.resume(returning: callback); return }
        let cancelled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
        let code = (error as NSError?).map { "google \($0.code)" }
        c.resume(throwing: cancelled ? SocialAuthError.cancelled : SocialAuthError.failed("Google", code: code))
      }
      s.presentationContextProvider = me
      s.prefersEphemeralWebBrowserSession = false
      me.session = s
      s.start()
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { keyWindow() }
}

@MainActor
private func keyWindow() -> UIWindow {
  UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    .flatMap(\.windows).first { $0.isKeyWindow } ?? UIWindow()
}
