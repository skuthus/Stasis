import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let stasisConfig = UTType(exportedAs: "app.stasis.config", conformingTo: .json)
}

@main
struct StasisMacApp: App {
    @State private var model = AppModel()
    @State private var infos = AppInfoStore()
    @State private var updates = UpdateChecker()

    var body: some Scene {
        Window("Stasis", id: "main") {
            MainView()
                .environment(model)
                .environment(infos)
                .environment(updates)
                .onOpenURL { url in model.importConfig(from: url) }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await updates.checkManually() } }
                    .disabled(updates.checking)
            }
            CommandGroup(after: .newItem) {
                Button("Import Setup…") { importSetup() }
                    .keyboardShortcut("o")
                Button("Export Setup…") { exportSetup() }
                    .keyboardShortcut("e")
                Divider()
                Button("Back Up Stasis Key…") { model.identitySheet = .backup }
                    .disabled(!model.hasIdentity)
                Button("Restore Stasis Key…") { model.identitySheet = .restore }
                    .disabled(model.hasIdentity)
            }
            CommandGroup(replacing: .help) {
                Button("Welcome to Stasis") { model.showWelcome = true }
                Button("Stasis Guide on GitHub") {
                    if let url = URL(string: "https://github.com/skuthus/Stasis/blob/main/docs/GUIDE.md") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Divider()
                Button("Copy Diagnostics") {
                    Task {
                        let report = await model.diagnosticsReport()
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(report, forType: .string)
                        model.notice = "Diagnostics copied to the clipboard."
                    }
                }
            }
            CommandGroup(replacing: .printItem) {
                Button("Show Emergency Card…") { model.showEmergencyCard = true }
                    .disabled(model.savedEmergencyCode == nil)
                Button("Print Stasis Card…") {
                    if let code = model.savedEmergencyCode {
                        CardPrinter.print(code: code, deviceName: model.device?.name, created: model.savedEmergencyCodeDate)
                    }
                }
                .keyboardShortcut("p")
                .disabled(model.savedEmergencyCode == nil)
            }
        }
    }

    @MainActor
    private func importSetup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.stasisConfig, .json]
        panel.message = "Choose a .stasis setup file to load."
        if panel.runModal() == .OK, let url = panel.url {
            model.importConfig(from: url)
        }
    }

    @MainActor
    private func exportSetup() {
        let panel = NSSavePanel()
        let safeName = model.config.name.trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = "\(safeName.isEmpty ? "Stasis" : safeName).stasis"
        panel.allowedContentTypes = [.stasisConfig]
        if panel.runModal() == .OK, let url = panel.url {
            model.exportConfig(to: url)
        }
    }
}
