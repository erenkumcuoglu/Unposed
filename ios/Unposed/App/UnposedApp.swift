import SwiftUI

@main
struct UnposedApp: App {
  @State private var model = AppModel()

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
