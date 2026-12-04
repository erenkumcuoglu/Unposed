import SwiftUI

@main
struct UnposedApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @State private var model = AppModel()

  init() {
    Telemetry.configure()
    Task { @MainActor in AdMeasurement.shared.resume() }
  }

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(model)
        .preferredColorScheme(.dark)
        .tint(Palette.accent)
        .task { model.start() }
    }
  }
}
