import SwiftUI

/// Kayıttan sonra: "Şehrini konumundan alalım." Şehir sorulmaz; yaklaşık konumdan bulunur.
struct LocationAskView: View {
  @Environment(AppModel.self) private var model
  @State private var busy = false

  var body: some View {
    ZStack(alignment: .bottom) {
      Color.black.opacity(0.6).ignoresSafeArea()
      VStack(alignment: .leading, spacing: 0) {
        Capsule().fill(Palette.line).frame(width: 36, height: 5).frame(maxWidth: .infinity).padding(.bottom, 18)
        Text("Şehrini konumundan alalım.").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
        Text("Profilinde yalnızca şehrin görünür. Tam konumun kimseyle paylaşılmaz.")
          .font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.top, 8).padding(.bottom, 18)
        Button { locate() } label: {
          if busy { ProgressView().tint(Palette.accentInk) } else { Text("Konumumu kullan") }
        }
        .buttonStyle(.pill(.accent)).padding(.top, 10)
        Button("İzin verme") { model.phase = .locationWall }.buttonStyle(.pill(.ghost)).padding(.top, 10)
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
        model.phase = .locationWall
      } catch LocationService.Failure.unavailable {
        model.show("Konumun alınamadı. Biraz sonra yeniden dene.")
      } catch {
        model.show(AppError.from(error).localizedDescription)
      }
    }
  }
}

/// İzin verilmezse geçilemeyen açıklama ekranı; elle şehir girişi yok (karar 2026-11-27).
struct LocationWallView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ZStack {
        ForEach(0..<3) { i in
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: [Color(hue: [0.05, 0.6, 0.1][i], saturation: 0.15, brightness: 0.45), Palette.raised],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: 108, height: 144)
            .rotationEffect(.degrees([-8, 3, 9][i]))
            .offset(x: [-100, 0, 100][i], y: [30, 0, 44][i])
        }
        Image(systemName: "mappin.and.ellipse").font(.system(size: 26, weight: .semibold)).foregroundStyle(Palette.accentInk)
          .frame(width: 64, height: 64).background(Palette.accent, in: Circle()).offset(y: 30)
      }
      .frame(maxWidth: .infinity).frame(height: 250).padding(.top, 20)
      .accessibilityHidden(true)
      Spacer()
      Text("Konum olmadan akış açılmıyor.").font(Typo.display(38)).displayTracking(38).foregroundStyle(Palette.paper)
        .padding(.bottom, 12)
      Text("Unposed sana şehrindeki kareleri gösterir; şehrini bilmeden akışı açamayız. Yalnızca şehrin görünür, tam konumun saklanmaz.")
        .font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.bottom, 28)
      Button("Ayarlar'dan konuma izin ver") {
        if model.location.isDenied {
          openURL(URL(string: UIApplication.openSettingsURLString)!)
        } else {
          model.phase = .location // henüz hiç sorulmadıysa sistem penceresi açılır
        }
      }
      .buttonStyle(.pill(.accent))
    }
    .padding(.horizontal, 24).padding(.top, 48).padding(.bottom, 16)
  }
}
