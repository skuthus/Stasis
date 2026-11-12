import StasisKit
import SwiftUI

struct MainView: View {
    @Environment(AppModel.self) private var model
    @State private var section: Section = .start
    @State private var settingUp = false
    @State private var stopping = false
    @State private var installing: [String]?

    enum Section: String, CaseIterable, Identifiable {
        case start = "Start", apps = "Apps", web = "Web", touches = "Touches"
        var id: Self { self }
    }

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            PhonePreview()
                .frame(maxHeight: .infinity)
                .padding(.horizontal, 40)
                .background(.background.secondary)
            Divider()
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .padding(.horizontal, 24).padding(.vertical, 14)
                Divider()
                Group {
                    switch section {
                    case .start: StartSection()
                    case .apps: AppsSection()
                    case .web: WebSection()
                    case .touches: TouchesSection()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: 420)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DeviceBar(settingUp: $settingUp, stopping: $stopping, installing: $installing)
        }
        .frame(minWidth: 900, minHeight: 760)
        .sheet(isPresented: $settingUp) { SetupFlow() }
        .sheet(isPresented: $stopping) { StopUsingFlow() }
        .sheet(isPresented: $model.showWelcome) { WelcomeFlow() }
        .sheet(isPresented: Binding(get: { installing != nil }, set: { if !$0 { installing = nil } })) {
            InstallAppsSheet(apps: installing ?? [])
        }
        .sheet(item: $model.lockedSummary) { LockedView(summary: $0) }
        .sheet(item: $model.identitySheet) { IdentityBackupSheet(mode: $0) }
        .alert("Something went wrong", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
        .task { model.startMonitoring() }
    }
}

struct DeviceBar: View {
    @Environment(AppModel.self) private var model
    @Binding var settingUp: Bool
    @Binding var stopping: Bool
    @Binding var installing: [String]?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let busy = model.busy {
                ProgressView().controlSize(.small)
                Text(busy).foregroundStyle(.secondary)
            } else if let device = model.device, model.isOurs(device) {
                Button("Stop Using Stasis…") { stopping = true }
                Button(device.stasisProfiles.isEmpty ? "Lock iPhone" : "Apply Changes") {
                    Task {
                        let missing = await model.missingApps()
                        if missing.isEmpty { await model.apply() } else { installing = missing }
                    }
                }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.hasChanges || !model.hasIdentity)
            } else {
                Button("Set Up iPhone…") { settingUp = true }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var symbol: String {
        guard let device = model.device else { return "iphone.slash" }
        return device.stasisProfiles.isEmpty ? "iphone" : "iphone.badge.checkmark"
    }

    private var title: String {
        guard model.toolsInstalled else { return "Apple Configurator’s tools are missing" }
        guard let device = model.device else { return "No iPhone connected" }
        return device.name
    }

    private var subtitle: String {
        guard model.toolsInstalled else { return "Click Set Up iPhone… and Stasis shows you how to install them." }
        guard let device = model.device else { return "Plug in your iPhone with a cable." }
        let base = "iOS \(device.osVersion)"
        if !model.isOurs(device) { return "\(base) · not set up by this Mac yet" }
        if device.stasisProfiles.isEmpty { return "\(base) · linked, limits off" }
        return model.hasChanges ? "\(base) · locked · you have changes to apply" : "\(base) · locked"
    }
}

/// The moment the phone is done: calm, and the one thing to write down.
struct LockedView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @State private var backingUp = false
    let summary: AppModel.LockedSummary
    @State private var appeared = false
    @State private var savedTo: String?
    @State private var saveError: String?

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.tint)
                .scaleEffect(appeared ? 1 : 0.6).opacity(appeared ? 1 : 0)
            Text("\(summary.deviceName) is ready.").font(.title2.weight(.semibold))
            Text("Only what you chose is on it now. Enjoy the quiet.")
                .foregroundStyle(.secondary)
            Label {
                Text("One last touch: swipe right on the first home screen page to see your widgets, then long-press to remove any you don’t want. iOS doesn’t let Stasis clear them for you.")
            } icon: {
                Image(systemName: "widget.small")
            }
            .font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let code = summary.emergencyCode {
                VStack(spacing: 8) {
                    Text("Emergency access code").font(.caption).foregroundStyle(.secondary)
                    Text(code).font(.system(.title, design: .monospaced).weight(.medium)).textSelection(.enabled)
                    Text("Print your Stasis card, or write the code down, and keep it somewhere safe. Applying again makes a new one.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        Button("Print Card…", systemImage: "printer") { CardPrinter.print(code: code, deviceName: summary.deviceName) }
                        if let savedTo {
                            Label("Saved to \(savedTo)", systemImage: "checkmark.icloud").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Button("Save to iCloud Drive", systemImage: "icloud.and.arrow.up") { save(code) }
                                .disabled(!EmergencyCodeFile.iCloudAvailable)
                                .help(EmergencyCodeFile.iCloudAvailable ? "Saves a text file to iCloud Drive › Stasis." : "iCloud Drive isn’t turned on for this Mac.")
                        }
                    }
                    .controlSize(.small)
                    if let saveError { Text(saveError).font(.caption).foregroundStyle(.red) }
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !model.identityBackedUp {
                Callout(.caution, "Back up your Stasis key. If this Mac is ever lost, the backup lets another Mac change the iPhone without erasing it.")
                Button("Back Up Stasis Key…") { backingUp = true }
            }
            Text("You can unplug your iPhone now.").foregroundStyle(.secondary)
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(width: 440)
        .onAppear { withAnimation(.spring(duration: 0.6, bounce: 0.3)) { appeared = true } }
        .sheet(isPresented: $backingUp) { IdentityBackupSheet(mode: .backup) }
    }

    private func save(_ code: String) {
        do {
            try EmergencyCodeFile.saveToICloud(code: code, deviceName: summary.deviceName)
            savedTo = "iCloud Drive › Stasis"
            saveError = nil
        } catch {
            saveError = "Couldn’t save: \(error.localizedDescription)"
        }
    }
}

/// The emergency code as a file in iCloud Drive, for people who'd rather not rely on paper alone.
enum EmergencyCodeFile {
    static let iCloudDrive = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Mobile Documents/com~apple~CloudDocs", directoryHint: .isDirectory)

    static var iCloudAvailable: Bool { FileManager.default.fileExists(atPath: iCloudDrive.path) }

    /// Overwrites the previous file: only the newest code works, so only the newest is kept.
    static func saveToICloud(code: String, deviceName: String) throws {
        let folder = iCloudDrive.appending(path: "Stasis", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let date = Date().formatted(date: .long, time: .shortened)
        let text = """
            Stasis emergency access code

            \(code)

            Phone: \(deviceName)
            Made: \(date)

            On the iPhone, open Settings › General › VPN & Device Management › Stasis · Web,
            tap Remove Profile, and enter this code. The web opens until the phone is locked
            again from the Mac, which makes a new code.
            """
        try text.write(to: folder.appending(path: "Emergency Code.txt"), atomically: true, encoding: .utf8)
    }
}
