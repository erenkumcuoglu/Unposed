import SwiftUI

/// Kayıttan sonra: "Şehrini konumundan alalım." İzin verilmezse ya da il bulunamazsa ili elle seçer (CityPickView, d27).
struct LocationAskView: View {
  @Environment(AppModel.self) private var model
  @State private var busy = false

  var body: some View {
    ZStack(alignment: .bottom) {
      MapIllustration()
      VStack(alignment: .leading, spacing: 0) {
        Capsule().fill(Palette.line).frame(width: 36, height: 5).frame(maxWidth: .infinity).padding(.bottom, 18)
        Text("Şehrini konumundan alalım.").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
        Text("Profilinde yalnızca şehrin görünür. Tam konumun kimseyle paylaşılmaz.")
          .font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.top, 8).padding(.bottom, 18)
        Button { locate() } label: {
          if busy { ProgressView().tint(Palette.accentInk) } else { Text("Konumumu kullan") }
        }
        .buttonStyle(.pill(.accent)).padding(.top, 10)
        Button("Şehrimi kendim seçeyim") { model.phase = .cityPick }.buttonStyle(.pill(.ghost)).padding(.top, 10)
      }
      .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 30)
      .background(Palette.surface, in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
      .disabled(busy)
    }
    .ignoresSafeArea(edges: .bottom)
  }

  private func locate() {
    busy = true
    Task {
      defer { busy = false }
      do {
        try await model.updateCity(announce: true)
        model.cameraOpen = true // prototip: konumdan sonra doğrudan kamera
      } catch LocationService.Failure.denied {
        model.phase = .cityPick
      } catch LocationService.Failure.unavailable {
        model.show("Konumun alınamadı. Şehrini listeden seçebilirsin.")
        model.phase = .cityPick
      } catch let e where AppError.from(e).code == "outside_service_area" {
        model.show("Konumundan şehir bulamadık. Şehrini listeden seç.")
        model.phase = .cityPick
      } catch {
        model.show(AppError.from(error).errorDescription)
      }
    }
  }
}

/// Konum izni yoksa ya da konumdan il bulunamazsa ev şehri listeden seçilir; yalnızca kayıtta, bir kez (Eren, d27, 2026-12-02).
/// Sonradan ev şehri elle değişmez; başka şehrin akışına bakmak (CitySheet) aynen kalır.
struct CityPickView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL
  @State private var choice: City?
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Şehrini seç.").font(Typo.display(38)).displayTracking(38).foregroundStyle(Palette.paper)
      Text("Akışında bu şehrin kareleri görünür, profilinde de bu şehir yazar. Ev şehrin sonradan değiştirilemez; başka şehirlerin akışına her zaman bakabilirsin.")
        .font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.top, 10).padding(.bottom, 16)
      Button(model.location.isDenied ? "Ayarlar'dan konuma izin ver" : "Konumumu kullan") {
        if model.location.isDenied {
          openURL(URL(string: UIApplication.openSettingsURLString)!)
        } else {
          model.phase = .location
        }
      }
      .font(Typo.body(15, weight: .semibold)).foregroundStyle(Palette.accent).padding(.bottom, 14)
      CityList(busy: busy) { choice = $0 }
    }
    .padding(.horizontal, 24).padding(.top, 48)
    .confirmationDialog(choice.map { "Ev şehrin \($0.name) olsun mu?" } ?? "",
                        isPresented: Binding(get: { choice != nil }, set: { if !$0 { choice = nil } }),
                        titleVisibility: .visible, presenting: choice) { c in
      Button("\(c.name) olsun") { Task { await save(c) } }
      Button("Vazgeç", role: .cancel) {}
    } message: { _ in
      Text("Ev şehrin sonradan değiştirilemez.")
    }
  }

  private func save(_ c: City) async {
    busy = true; defer { busy = false }
    do {
      let s = try await API.setHomeCity(c.id)
      Telemetry.step(.city)
      model.apply(s)
      model.show("Şehrin \(c.name) olarak ayarlandı.")
      if model.phase == .main { model.cameraOpen = true }
    } catch {
      model.show(AppError.from(error).errorDescription)
    }
  }
}
