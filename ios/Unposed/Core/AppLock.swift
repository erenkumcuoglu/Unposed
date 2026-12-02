import LocalAuthentication
import Observation
import SwiftUI
import UIKit

/// İsteğe bağlı uygulama kilidi (Face ID / Touch ID, yoksa telefon şifresi).
/// Ayar cihazda tutulur; açıksa uygulama her açılışta ve arka plandan dönüşte kilitlenir.
/// Kilit ekranı ayrı bir pencerede gösterilir, böylece sohbet, kamera gibi tam ekran sayfaları da örter.
@MainActor
@Observable
final class AppLock {
  private let defaults = UserDefaults.standard
  private enum Key { static let enabled = "applock.enabled", asked = "applock.asked" }

  var enabled: Bool { didSet { defaults.set(enabled, forKey: Key.enabled) } }
  /// İlk açılışta bir kez sorulur.
  var asked: Bool { didSet { defaults.set(asked, forKey: Key.asked) } }
  private(set) var locked: Bool
  /// Uygulama değiştiricide içerik görünmesin diye (arka plana geçerken).
  private(set) var covered = false
  private var authenticating = false
  private var window: UIWindow?

  init() {
    enabled = defaults.bool(forKey: "applock.enabled")
    asked = defaults.bool(forKey: "applock.asked")
    locked = defaults.bool(forKey: "applock.enabled")
  }

  /// Cihazda kilit kullanılabilir mi (biyometri ya da en azından şifre)?
  var available: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

  var biometry: LABiometryType {
    let c = LAContext()
    _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    return c.biometryType
  }

  /// "Face ID", "Touch ID" ya da "telefon şifresi".
  var methodName: String {
    switch biometry {
    case .faceID: "Face ID"
    case .touchID: "Touch ID"
    case .opticID: "Optic ID"
    default: "telefon şifresi"
    }
  }

  var symbol: String {
    switch biometry {
    case .faceID: "faceid"
    case .touchID: "touchid"
    case .opticID: "opticid"
    default: "lock"
    }
  }

  /// Kimlik doğrulama; başarılıysa true.
  func authenticate(reason: String = "Unposed'un kilidini açmak için") async -> Bool {
    guard !authenticating else { return false }
    authenticating = true
    defer { authenticating = false }
    let context = LAContext()
    context.localizedCancelTitle = "Vazgeç"
    do {
      return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    } catch {
      return false
    }
  }

  /// Açmak ve kapatmak kimlik doğrulama ister (telefonu eline alan biri kilidi kapatamasın).
  @discardableResult
  func setEnabled(_ on: Bool) async -> Bool {
    guard on != enabled else { return true }
    let ok = await authenticate(reason: on ? "Uygulama kilidini açmak için" : "Uygulama kilidini kapatmak için")
    if ok { enabled = on; asked = true; locked = false }
    update()
    return ok
  }

  // MARK: Yaşam döngüsü

  func sceneChanged(to phase: ScenePhase) {
    guard enabled else { covered = false; locked = false; update(); return }
    switch phase {
    case .background:
      locked = true; covered = true
    case .inactive:
      // Face ID penceresi de sahneyi kısa süre "inactive" yapar; o sırada örtme.
      if !authenticating { covered = true }
    case .active:
      covered = false
      if locked { Task { await unlock() } }
    @unknown default: break
    }
    update()
  }

  func unlock() async {
    guard enabled, locked else { return }
    if await authenticate() { locked = false }
    update()
  }

  /// Kilit penceresini durumla eşitler.
  func update() {
    let show = enabled && (locked || covered)
    if show {
      if window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.overrideUserInterfaceStyle = .dark
        w.rootViewController = UIHostingController(rootView: LockScreen(lock: self))
        w.rootViewController?.view.backgroundColor = .clear
        window = w
      }
      window?.isHidden = false
    } else {
      window?.isHidden = true
    }
  }
}

/// Kilit ekranı: kilitliyken açma düğmesi, yalnızca örtülüyken sade logo.
private struct LockScreen: View {
  let lock: AppLock
  var body: some View {
    ZStack {
      Palette.ink.ignoresSafeArea()
      VStack(spacing: 18) {
        Spacer()
        Logo(size: 40)
        if lock.locked {
          Text("Sohbetlerin kilitli.").font(Typo.body(16)).foregroundStyle(Palette.muted)
          Spacer()
          Button {
            Task { await lock.unlock() }
          } label: {
            Label("\(lock.methodName.capitalizedFirst) ile aç", systemImage: lock.symbol)
          }
          .buttonStyle(.pill(.paper))
          .padding(.horizontal, 24).padding(.bottom, 24)
        } else {
          Spacer()
        }
      }
    }
  }
}

extension String {
  var capitalizedFirst: String { prefix(1).uppercased(with: Locale(identifier: "tr_TR")) + dropFirst() }
}

/// İlk açılışta bir kez: uygulama kilidi istiyor musun?
struct AppLockOfferView: View {
  @Environment(AppModel.self) private var model
  @State private var busy = false

  var body: some View {
    let lock = model.lock
    VStack(alignment: .leading, spacing: 0) {
      Spacer()
      Image(systemName: lock.symbol).font(.system(size: 54, weight: .regular)).foregroundStyle(Palette.accent)
        .padding(.bottom, 24)
      Text("Sohbetlerin\nsende kalsın.").font(Typo.display(44)).displayTracking(44).foregroundStyle(Palette.paper)
      Text("Unposed'u her açtığında \(lock.methodName) sorulsun mu? Telefonun başkasının elindeyken kareler ve mesajlar görünmez.")
        .font(Typo.body(16)).foregroundStyle(Palette.muted).padding(.top, 12)
      Spacer()
      Button {
        Task {
          busy = true
          _ = await lock.setEnabled(true)
          busy = false
          finish()
        }
      } label: {
        if busy { ProgressView().tint(Palette.accentInk) } else { Text("\(lock.methodName.capitalizedFirst) ile kilitle") }
      }
      .buttonStyle(.pill(.accent)).disabled(busy)
      Button("Şimdi değil") { finish() }.buttonStyle(.pill(.ghost)).padding(.top, 10).disabled(busy)
      Text("Bunu istediğin zaman Profil'den değiştirebilirsin.").font(Typo.body(13)).foregroundStyle(Palette.muted)
        .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 8)
    }
    .padding(.horizontal, 24)
  }

  private func finish() {
    model.lock.asked = true
    Telemetry.step(.appLock)
    if let s = model.state { model.apply(s) }
  }
}
