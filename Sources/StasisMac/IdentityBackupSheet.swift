import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Saves or restores the supervision identity as a password-protected .p12 file.
struct IdentityBackupSheet: View {
    let mode: AppModel.IdentitySheet
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirm = ""
    @State private var file: URL?
    @State private var error: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(mode == .backup ? "Back up your Stasis key" : "Restore your Stasis key")
                .font(.title2.weight(.semibold))
            Text(mode == .backup
                 ? "Your Stasis key is what lets this Mac manage your iPhone. If this Mac is lost or replaced, this backup lets another Mac take over without erasing the iPhone. Save it somewhere apart from this Mac, like iCloud Drive or a USB stick, and keep the password safe."
                 : "Choose the key backup you saved from the Mac that set up your iPhone, and enter its password. This Mac can then manage the iPhone without erasing it.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if mode == .restore {
                HStack {
                    Label(file?.lastPathComponent ?? "No backup chosen", systemImage: "doc")
                        .foregroundStyle(file == nil ? .secondary : .primary)
                    Spacer()
                    Button("Choose…", action: choose)
                }
            }
            SecureField("Password", text: $password)
            if mode == .backup {
                SecureField("Password again", text: $confirm)
                Text("At least 8 characters. Stasis can’t recover a forgotten password.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error { Text(error).font(.callout).foregroundStyle(.red) }

            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(mode == .backup ? "Save Backup…" : "Restore") { Task { await run() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!ready || working)
            }
        }
        .padding(24)
        .frame(width: 440)
    }

    private var ready: Bool {
        switch mode {
        case .backup: password.count >= 8 && password == confirm
        case .restore: file != nil && !password.isEmpty
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pkcs12]
        panel.message = "Choose your Stasis key backup."
        if panel.runModal() == .OK { file = panel.url }
    }

    private func run() async {
        working = true
        defer { working = false }
        do {
            switch mode {
            case .backup:
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "Stasis Key.p12"
                panel.allowedContentTypes = [.pkcs12]
                if EmergencyCodeFile.iCloudAvailable { panel.directoryURL = EmergencyCodeFile.iCloudDrive }
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try await model.backUpIdentity(to: url, password: password)
            case .restore:
                guard let file else { return }
                try await model.restoreIdentity(from: file, password: password)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
