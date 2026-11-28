import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    @Bindable var model = model
    ZStack {
      Palette.ink.ignoresSafeArea()
      switch model.phase {
      case .loading: ProgressView().tint(Palette.muted)
      case .misconfigured:
        EmptyCard(title: "Sunucu ayarı eksik.", message: "Bu derlemenin Supabase adresi boş. Config/Release.xcconfig dosyasını doldur.")
          .padding(24)
      case .splash: SplashView()
      case .signIn: SignInView()
      case .setup: SetupView()
      case .appLockOffer: AppLockOfferView()
      case .location: LocationAskView()
      case .locationWall: LocationWallView()
      case .main: MainView()
      }
    }
    .animation(Motion.ease, value: model.phase)
    .toastHost()
    .paywallHost()
    .fullScreenCover(isPresented: $model.cameraOpen) { CameraView() }
    .onAppear { model.lock.update(); if model.lock.locked { Task { await model.lock.unlock() } } }
    .onChange(of: scenePhase) { _, phase in
      model.lock.sceneChanged(to: phase)
      // Ayarlar'dan konum izni verip dönen kullanıcı için duvarı yeniden dene.
      if phase == .active, model.phase == .locationWall, model.location.isAuthorized {
        Task { try? await model.updateCity(announce: true); if model.phase == .main { model.cameraOpen = true } }
      }
    }
  }
}
