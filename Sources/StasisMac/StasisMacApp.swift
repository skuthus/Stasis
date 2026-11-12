import SwiftUI

@main
struct StasisMacApp: App {
    @State private var model = AppModel()
    @State private var infos = AppInfoStore()

    var body: some Scene {
        Window("Stasis", id: "main") {
            MainView()
                .environment(model)
                .environment(infos)
        }
        .windowResizability(.contentMinSize)
    }
}
