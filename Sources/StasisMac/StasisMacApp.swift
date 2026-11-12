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
        .commands {
            CommandGroup(after: .newItem) {
                Button("Back Up Stasis Key…") { model.identitySheet = .backup }
                    .disabled(!model.hasIdentity)
                Button("Restore Stasis Key…") { model.identitySheet = .restore }
                    .disabled(model.hasIdentity)
            }
            CommandGroup(replacing: .help) {
                Button("Welcome to Stasis") { model.showWelcome = true }
            }
            CommandGroup(replacing: .printItem) {
                Button("Print Stasis Card…") {
                    if let code = model.savedEmergencyCode { CardPrinter.print(code: code, deviceName: model.device?.name) }
                }
                .keyboardShortcut("p")
                .disabled(model.savedEmergencyCode == nil)
            }
        }
    }
}
