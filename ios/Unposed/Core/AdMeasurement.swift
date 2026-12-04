import AppTrackingTransparency
import FacebookCore
import Foundation
import Observation
import StoreKit
import SwiftUI
import TikTokBusinessSDK

/// Reklam ölçümü (Eren, 2026-12-04): Meta ve TikTok. Rıza önce:
/// - SDK'lar yalnız kullanıcı ön ekranı geçip ATT'de izin verirse başlatılır; reddedilirse hiç başlatılmaz.
/// - Otomatik olaylar, reklam kimliği toplama ve gelişmiş eşleştirme kapalı (Info.plist ve aşağıdaki ayarlar).
/// - Gönderilen olaylar: SDK'nın uygulama açılışı, kayıt tamamlandı, ilk kare, satın alma (tutar ve para birimi).
///   Kare içeriği, mesaj, konum, ad, e-posta gönderilmez.
/// - Profil → "Reklam ölçümü" rızayı geri çeker: olay gönderimi durur, o oturumda SDK'ların ağ isteği kesilir
///   (TikTok'un ön plana her gelişte yaptığı ayar isteği dahil), bir sonraki açılışta SDK'lar hiç başlatılmaz.
/// - Her verme ve geri alma sunucuya yazılır (public.ad_consent, metin sürümüyle); bağlantı yoksa sonra yeniden denenir.
/// - SKAdNetwork dönüşüm değeri (kayıt 1, ilk kare 2, satın alma 3) rızadan bağımsız güncellenir: Apple'ın toplu
///   ölçümü, üçüncü tarafa veri gitmez.
/// Değerler xcconfig'te (META_APP_ID, META_CLIENT_TOKEN, TIKTOK_APP_ID, TIKTOK_ACCESS_TOKEN); derlemedeki boşsa sunucudaki
/// app_config (meta_app_id, meta_client_token, tiktok_app_id, tiktok_sdk_token) kullanılır. İkisi de boşsa hiçbir şey yapılmaz.
@MainActor
@Observable
final class AdMeasurement {
  static let shared = AdMeasurement()

  enum Consent: String { case granted, denied }

  private let defaults = UserDefaults.standard
  private let consentKey = "ads.consent"
  private let pendingRegistrationKey = "ads.pendingRegistration"
  private let firstPhotoKey = "ads.firstPhotoSent"
  private let skanKey = "ads.skanValue"
  private let pendingRecordKey = "ads.pendingRecord"
  /// Rıza metninin sürümü (legal/tr/acik-riza-metinleri.md → "Reklam ölçümü"). Metin değişirse artar.
  static let textVersion = "2026-12-04"
  private var everStarted = false
  private static let appStoreID = "6842466826"

  private(set) var consent: Consent?
  private(set) var started = false
  /// Sunucudaki app_config (AppModel.apply her durumda günceller).
  private var remote = RemoteConfig()

  func update(config: RemoteConfig) {
    let wasConfigured = configured
    remote = config
    if !wasConfigured && configured { resume() }
    flushRecord()
  }

  private var metaAppID: String? { AppInfo.metaAppID ?? remote.string("meta_app_id") }
  private var metaClientToken: String? { AppInfo.metaClientToken ?? remote.string("meta_client_token") }
  private var tiktokAppID: String? { AppInfo.tiktokAppID ?? remote.string("tiktok_app_id") }
  private var tiktokToken: String? { AppInfo.tiktokAccessToken ?? remote.string("tiktok_sdk_token") }

  private init() { consent = defaults.string(forKey: consentKey).flatMap(Consent.init(rawValue:)) }

  private var metaReady: Bool { metaAppID != nil && metaClientToken != nil }
  private var tiktokReady: Bool { tiktokAppID != nil && tiktokToken != nil }
  /// Anahtarlardan en az biri girilmişse ölçüm var demektir (rıza ekranı ve Profil satırı yalnız o zaman görünür).
  var configured: Bool { metaReady || tiktokReady }
  var enabled: Bool { consent == .granted && ATTrackingManager.trackingAuthorizationStatus == .authorized }

  /// Kayıt bittikten sonra bir kez: ön ekran gösterilmeli mi?
  var shouldAsk: Bool {
    configured && consent == nil && ATTrackingManager.trackingAuthorizationStatus == .notDetermined
  }

  /// Açılışta: daha önce rıza verildiyse SDK'ları başlatır. Sistem ayarında izin geri alındıysa rıza da düşer.
  func resume() {
    guard configured else { return }
    switch ATTrackingManager.trackingAuthorizationStatus {
    case .authorized: if consent == .granted { start() }
    case .denied, .restricted: if consent == .granted { setConsent(.denied) }
    default: break
    }
  }

  /// Ön ekrandaki "Devam": ATT penceresi. İzin verilirse başlar, verilmezse hiç başlamaz.
  func requestAuthorization() async {
    let status = await ATTrackingManager.requestTrackingAuthorization()
    setConsent(status == .authorized ? .granted : .denied)
    if status == .authorized { start() }
  }

  /// Profil → Reklam ölçümü.
  func setEnabled(_ on: Bool) async -> Bool {
    if !on {
      setConsent(.denied)
      stop()
      return true
    }
    switch ATTrackingManager.trackingAuthorizationStatus {
    case .notDetermined:
      await requestAuthorization()
      return enabled
    case .authorized:
      setConsent(.granted); start(); return true
    default:
      return false // sistem ayarından izin verilmeli
    }
  }

  // MARK: Olaylar

  func registrationCompleted() {
    updateConversion(1)
    if started { sendRegistration() } else { defaults.set(true, forKey: pendingRegistrationKey) }
  }

  func photoPosted() {
    guard !defaults.bool(forKey: firstPhotoKey) else { return }
    defaults.set(true, forKey: firstPhotoKey)
    updateConversion(2)
    guard started else { return }
    if metaReady { AppEvents.shared.logEvent(AppEvents.Name("first_photo")) }
    if tiktokReady { TikTokBusiness.trackTTEvent(TikTokBaseEvent(eventName: "first_photo")) }
  }

  func purchased(price: Double, currency: String) {
    updateConversion(3)
    guard started, price > 0, !currency.isEmpty else { return }
    if metaReady { AppEvents.shared.logPurchase(amount: price, currency: currency) }
    if tiktokReady {
      let e = TikTokBaseEvent(eventName: "Purchase")
      e.addProperty(withKey: "value", value: price)
      e.addProperty(withKey: "currency", value: currency)
      TikTokBusiness.trackTTEvent(e)
    }
  }

  // MARK: İç

  private func setConsent(_ c: Consent) {
    let changed = consent != c
    consent = c
    defaults.set(c.rawValue, forKey: consentKey)
    if changed {
      defaults.set(c == .granted, forKey: pendingRecordKey)
      flushRecord()
    }
  }

  /// Bekleyen rıza kaydını sunucuya yazar (oturum yoksa ya da bağlantı yoksa sonraki güncellemede yeniden dener).
  private func flushRecord() {
    guard let granted = defaults.object(forKey: pendingRecordKey) as? Bool else { return }
    Task {
      do {
        try await API.recordAdConsent(granted: granted, version: Self.textVersion)
        if (defaults.object(forKey: pendingRecordKey) as? Bool) == granted { defaults.removeObject(forKey: pendingRecordKey) }
      } catch {
        Log.ads.error("ad consent record failed: \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  private func start() {
    guard enabled, !started else { return }
    started = true
    if everStarted {
      // Aynı oturumda kapatılıp yeniden açıldı: SDK'lar zaten bellekte.
      if metaReady { AppEvents.shared.flushBehavior = .auto; Settings.shared.isAdvertiserIDCollectionEnabled = true }
      if tiktokReady { TikTokBusiness.setTrackingEnabled(true) }
      if defaults.bool(forKey: pendingRegistrationKey) { sendRegistration() }
      return
    }
    everStarted = true
    if metaReady, let id = metaAppID, let token = metaClientToken {
      Settings.shared.appID = id
      Settings.shared.clientToken = token
      Settings.shared.isAutoLogAppEventsEnabled = false
      Settings.shared.isAdvertiserIDCollectionEnabled = true // yalnız ATT izni varken buraya gelinir
      ApplicationDelegate.shared.initializeSDK()
      AppEvents.shared.activateApp()
    }
    if tiktokReady, let app = tiktokAppID, let token = tiktokToken,
       let config = TikTokConfig(accessToken: token, appId: Self.appStoreID, tiktokAppId: app) {
      config.disableAutomaticTracking()
      config.disablePaymentTracking()
      config.disableAutoEnhancedDataPostbackEvent()
      TikTokBusiness.initializeSdk(config)
    }
    if defaults.bool(forKey: pendingRegistrationKey) { sendRegistration() }
  }

  /// Geri alma. SDK'lar bellekten çıkarılamaz; bu oturumda gönderim ve ağ istekleri kesilir, bir sonraki açılışta
  /// rıza "denied" olduğu için hiç başlatılmazlar (resume()).
  private func stop() {
    guard started else { return }
    if metaReady {
      Settings.shared.isAdvertiserIDCollectionEnabled = false
      AppEvents.shared.flushBehavior = .explicitOnly // kuyruktaki olay gönderilmez
    }
    if tiktokReady {
      TikTokBusiness.setTrackingEnabled(false)
      // TikTok, izleme kapalıyken de ön plana her gelişte ayar isteği atar (applicationDidBecomeActive → getGlobalConfig).
      NotificationCenter.default.removeObserver(TikTokBusiness.getInstance())
    }
    started = false
  }

  private func sendRegistration() {
    defaults.set(false, forKey: pendingRegistrationKey)
    if metaReady { AppEvents.shared.logEvent(.completedRegistration) }
    if tiktokReady { TikTokBusiness.trackTTEvent(TikTokBaseEvent(eventName: "Registration")) }
  }

  /// SKAdNetwork: değer yalnız artar. Kayıt 1, ilk kare 2, satın alma 3.
  private func updateConversion(_ value: Int) {
    guard value > defaults.integer(forKey: skanKey) else { return }
    defaults.set(value, forKey: skanKey)
    let coarse: SKAdNetwork.CoarseConversionValue = value >= 3 ? .high : value == 2 ? .medium : .low
    SKAdNetwork.updatePostbackConversionValue(value, coarseValue: coarse, lockWindow: false) { _ in }
  }
}


/// Rıza metinleri: legal/tr/acik-riza-metinleri.md → "Reklam ölçümü (kullanımda; 4 Aralık 2026)". Sürüm: AdMeasurement.textVersion.
/// Metin değişirse sürüm de değişir; Android'deki AdConsentText ile aynı tutulur.
enum AdConsentText {
  static let title = "Bizi nereden\nbuldun?"
  static let short = "Unposed'u hangi reklamdan bulduğunu ölçmek istiyoruz. İzin verirsen telefonundan Meta'ya ve TikTok'a reklam kimliğin, cihaz bilgilerin ve kayıt, ilk kare ve satın alma bilgisi gider; bu şirketler veriyi yurt dışında işler. Karelerin, mesajların ve konumun gitmez. Bir sonraki ekranda Apple iznini soracak."
  static let intro = "Unposed'u Meta'da (Facebook, Instagram) ve TikTok'ta reklamla tanıtıyoruz. Hangi reklamın işe yaradığını ölçmek için, iznin olursa telefonundan bu iki şirkete şunlar gider:"
  static let bullets = [
    "uygulamanın açıldığı, kaydını tamamladığın, ilk kareni paylaştığın (karenin kendisi değil) ve kredi aldığında tutarı ve para birimi,",
    "reklam kimliğin, cihaz modelin, işletim sistemi sürümün ve IP adresin.",
  ]
  static let rest = [
    "Adın, e-postan, karelerin, mesajların ve konumun gitmez. Uygulamada reklam göstermeyiz.",
    "Meta (Meta Platforms Ireland Ltd., İrlanda; Meta Platforms, Inc., ABD) ve TikTok (TikTok Technology Limited, İrlanda; TikTok Pte. Ltd., Singapur) bu bilgileri yurt dışında işler ve kendi gizlilik politikalarına göre saklar.",
    "İzin vermezsen hiçbir şey gitmez ve Unposed'u aynen kullanırsın. İznini istediğin an Profil → \"Reklam ölçümü\"nden geri alabilirsin; iPhone'da ayrıca Ayarlar → Gizlilik ve Güvenlik → İzleme'den. Ayrıntılar KVKK Aydınlatma Metni'nde.",
  ]
}

/// Tam metin ("Ayrıntılar" ve Profil'de açarken). `onContinue` verilirse altta "Devam" ve "Vazgeç" düğmeleri olur.
struct AdConsentDetailsView: View {
  var onContinue: (() -> Void)? = nil
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Text("Reklam ölçümü").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
          Text(AdConsentText.intro)
          VStack(alignment: .leading, spacing: 8) {
            ForEach(AdConsentText.bullets, id: \.self) { b in
              HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•"); Text(b) }
            }
          }
          ForEach(AdConsentText.rest, id: \.self) { Text($0) }
          Button("KVKK Aydınlatma Metni") { openURL(AppInfo.kvkk) }
            .font(Typo.body(15)).foregroundStyle(Palette.accent)
        }
        .font(Typo.body(15)).foregroundStyle(Palette.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 16)
      }
      if let onContinue {
        VStack(spacing: 10) {
          Button("Devam") { dismiss(); onContinue() }.buttonStyle(.pill(.accent))
          Button("Vazgeç") { dismiss() }.buttonStyle(.pill(.ghost))
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
      }
    }
    .presentationDetents([.large])
    .presentationBackground(Palette.surface)
    .presentationCornerRadius(28)
    .presentationDragIndicator(.visible)
  }
}

/// Kayıttan sonra bir kez, ATT penceresinden önce: neden sorduğumuzu anlatır. Tek düğme (Apple 5.1.1: ön ekran
/// sistem penceresini atlatan bir "hayır" düğmesi taşımaz); karar sistem penceresinde verilir.
struct AdConsentView: View {
  let done: () -> Void
  @State private var busy = false
  @State private var details = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Spacer()
      Image(systemName: "chart.bar.xaxis").font(.system(size: 50, weight: .regular)).foregroundStyle(Palette.accent)
        .padding(.bottom, 24)
      Text(AdConsentText.title).font(Typo.display(44)).displayTracking(44).foregroundStyle(Palette.paper)
      Text(AdConsentText.short)
        .font(Typo.body(16)).foregroundStyle(Palette.muted).padding(.top, 12)
      Button("Ayrıntılar") { details = true }
        .font(Typo.body(16)).foregroundStyle(Palette.accent).padding(.top, 10)
      Spacer()
      Button {
        Task {
          busy = true
          await AdMeasurement.shared.requestAuthorization()
          busy = false
          done()
        }
      } label: {
        if busy { ProgressView().tint(Palette.accentInk) } else { Text("Devam") }
      }
      .buttonStyle(.pill(.accent)).disabled(busy)
      Text("İstediğin zaman Profil'den kapatabilirsin.").font(Typo.body(13)).foregroundStyle(Palette.muted)
        .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 8)
    }
    .padding(.horizontal, 24)
    .background(Palette.ink.ignoresSafeArea())
    .sheet(isPresented: $details) { AdConsentDetailsView() }
  }
}
