import SwiftUI

@main
struct PhotoGalaxyApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() { NightShift.register() }

    var body: some Scene {
        WindowGroup {
            RootView().environment(model)
        }
        .onChange(of: scenePhase) { _, now in
            if now == .active { model.boot() }
            if now == .background { NightShift.schedule() }
        }
    }
}
