import CoreLocation

/// Yaklaşık konumdan il. Cihaz azaltılmış doğruluk verir; koordinat iki ondalığa (~1 km) yuvarlanır ve
/// Apple'ın adres çözümlemesine (CLGeocoder) de sunucuya da yalnızca yuvarlanmış değer gider. Sunucu yalnızca il kimliğini saklar.
/// İl adı sınırda doğru ili seçmek için (yalnız en yakın il merkezi Tuzla'yı Yalova sayıyor). Sunucuda il sınırıyla
/// eşleme gelince çözümleme kalkar (Android ile ortak karar, 2026-12-02).
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
  struct Fix { let latitude: Double; let longitude: Double; let area: String? }
  enum Failure: Error { case denied, unavailable }

  private let manager = CLLocationManager()
  private var authContinuation: CheckedContinuation<Void, Never>?
  private var locationContinuation: CheckedContinuation<CLLocation, Error>?

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyReduced
  }

  var isDenied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }
  var isAuthorized: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

  func requestPermission() async {
    guard manager.authorizationStatus == .notDetermined else { return }
    await withCheckedContinuation { c in
      authContinuation = c
      manager.requestWhenInUseAuthorization()
    }
  }

  func currentCity() async throws -> Fix {
    await requestPermission()
    guard isAuthorized else { throw Failure.denied }
    let loc = try await withCheckedThrowingContinuation { (c: CheckedContinuation<CLLocation, Error>) in
      locationContinuation = c
      manager.requestLocation()
    }
    let lat = (loc.coordinate.latitude * 100).rounded() / 100
    let lon = (loc.coordinate.longitude * 100).rounded() / 100
    let rounded = CLLocation(latitude: lat, longitude: lon)
    let placemark = try? await CLGeocoder().reverseGeocodeLocation(rounded, preferredLocale: Locale(identifier: "tr_TR")).first
    return Fix(latitude: lat, longitude: lon, area: placemark?.administrativeArea)
  }

  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    Task { @MainActor in
      guard manager.authorizationStatus != .notDetermined else { return }
      authContinuation?.resume(); authContinuation = nil
    }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let l = locations.last else { return }
    Task { @MainActor in locationContinuation?.resume(returning: l); locationContinuation = nil }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    Task { @MainActor in locationContinuation?.resume(throwing: Failure.unavailable); locationContinuation = nil }
  }
}
