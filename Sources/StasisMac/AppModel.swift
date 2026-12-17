import Foundation
import Observation
import StasisKit

/// Everything the window shows: the config being designed and the connected iPhone.
@MainActor @Observable
final class AppModel {
    var config: StasisConfig { didSet { save(config, to: Self.currentURL) } }
    private(set) var lastApplied: StasisConfig?

    private(set) var device: Device?
    private(set) var multipleDevices = false
    private(set) var busy: String?
    var error: String?
    /// Shown after a successful lock.
    var lockedSummary: LockedSummary?
    /// Queued while another sheet is still dismissing, so macOS SwiftUI doesn't drop it.
    private var pendingLockedSummary: LockedSummary?

    let identity = Identity.standard
    /// `identity.exists`, kept as state so menus and views update when it changes.
    private(set) var hasIdentity = Identity.standard.exists
    /// Set once the identity is backed up (or came from a backup), so setup stops nudging.
    var identityBackedUp = UserDefaults.standard.bool(forKey: "identityBackedUp") {
        didSet { UserDefaults.standard.set(identityBackedUp, forKey: "identityBackedUp") }
    }
    var identitySheet: IdentitySheet?
    /// Why the last Get-icon update had to wait (locked phone, or another app holding it); cleared when one gets through.
    private(set) var phoneWait: PhoneWait?

    enum PhoneWait { case locked, busy }
    /// Apple Configurator's command-line tools, rechecked while polling so setup notices the install.
    private(set) var toolsInstalled = Cfgutil.isInstalled
    /// The welcome walkthrough, shown once on first launch and from the Help menu.
    var showWelcome = !UserDefaults.standard.bool(forKey: "welcomed") {
        didSet { if !showWelcome { UserDefaults.standard.set(true, forKey: "welcomed") } }
    }
    /// The newest emergency code, for reprinting the card.
    private(set) var savedEmergencyCode: String?
    private(set) var savedEmergencyCodeDate: Date?
    var showEmergencyCard = false
    /// Non-blocking status message (e.g. "Diagnostics copied" or "Imported setup").
    var notice: String?
    private var monitor: Task<Void, Never>?
    /// Phones already checked against this identity, so the check runs once per phone.
    private var checkedECIDs: Set<String> = []

    enum IdentitySheet: String, Identifiable {
        case backup, restore
        var id: Self { self }
    }
    private var lastECIDs: [String] = []

    struct LockedSummary: Identifiable {
        let id = UUID()
        let emergencyCode: String?
        let deviceName: String
    }

    /// Phones this Mac supervised. A phone supervised elsewhere (or with an older identity) needs a fresh setup.
    private(set) var supervisedECIDs: Set<String> = []

    func isOurs(_ device: Device) -> Bool { device.isSupervised && supervisedECIDs.contains(device.ecid) }

    init() {
        supervisedECIDs = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: Self.supervisedURL))) ?? [])
        let saved = try? StasisConfig.load(from: Self.currentURL)
        config = saved ?? (try? Bundles.named("essentials")) ?? StasisConfig(name: "Essentials", mode: .keep, apps: [])
        lastApplied = try? StasisConfig.load(from: Self.appliedURL)
        savedEmergencyCode = (try? String(contentsOf: Self.emergencyCodeURL, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        if savedEmergencyCode != nil {
            savedEmergencyCodeDate = (try? Self.emergencyCodeURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }
    }

    /// True when the user removed Stasis · Web on the phone with their emergency code.
    var webUnlockedViaEmergency: Bool {
        guard let device, isOurs(device) else { return false }
        let installed = Set(device.stasisProfiles.map(\.identifier))
        let expected = ProfileBuilder.expectedProfileIDs(for: config)
        return installed.contains(ProfileBuilder.coreID)
            && expected.contains(ProfileBuilder.webID)
            && !installed.contains(ProfileBuilder.webID)
    }

    var hasChanges: Bool {
        if config != lastApplied { return true }
        guard let device else { return true }
        return Set(device.stasisProfiles.map(\.identifier)) != ProfileBuilder.expectedProfileIDs(for: config)
    }

    var cfgutil: Cfgutil { Cfgutil(identity: hasIdentity ? identity : nil, ecid: device?.ecid) }

    func flushPendingSummary() {
        guard let pending = pendingLockedSummary else { return }
        pendingLockedSummary = nil
        lockedSummary = pending
    }

    // MARK: Device monitoring

    func startMonitoring() {
        guard monitor == nil else { return }
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func poll() async {
        toolsInstalled = Cfgutil.isInstalled
        guard toolsInstalled, busy == nil else { return }
        let cfgutil = Cfgutil(identity: hasIdentity ? identity : nil)
        let ecids = (try? await Task.detached { try cfgutil.connectedECIDs() }.value) ?? []
        if ecids.count > 1 {
            multipleDevices = true
            lastECIDs = ecids
            device = nil
            return
        }
        multipleDevices = false
        let needsRetry = ecids.count == 1 && (device == nil || device?.pairingProhibited == true)
        if ecids != lastECIDs || needsRetry {
            lastECIDs = ecids
            await refreshDevice()
        }
    }

    func refreshDevice() async {
        guard Cfgutil.isInstalled else { device = nil; multipleDevices = false; return }
        let cfgutil = Cfgutil(identity: hasIdentity ? identity : nil), canPair = hasIdentity
        let outcome: Result<Device?, any Error> = await Task.detached {
            Result {
                let device = try cfgutil.device()
                // A phone that only pairs with its supervisor refuses us until we pair with the identity.
                guard let device, device.pairingProhibited, canPair else { return device }
                var targeted = cfgutil
                targeted.ecid = device.ecid
                try targeted.pair()
                return try targeted.device()
            }
        }.value
        switch outcome {
        case .success(let found):
            multipleDevices = false
            device = found
            await adoptIfOurs()
        case .failure(CfgutilError.multipleDevices):
            multipleDevices = true
            device = nil
        case .failure:
            device = nil
        }
    }

    /// A phone this identity supervises counts as ours even when this Mac didn't set it up:
    /// a restored backup, or a lost Supervised.json.
    private func adoptIfOurs() async {
        guard let device, device.isSupervised, device.organization == "Stasis", hasIdentity,
              !supervisedECIDs.contains(device.ecid), checkedECIDs.insert(device.ecid).inserted
        else { return }
        let cfgutil = self.cfgutil
        if (try? await Task.detached { try cfgutil.supervisesDevice() }.value) == true { recordSupervised(device.ecid) }
    }

    private func recordSupervised(_ ecid: String) {
        supervisedECIDs.insert(ecid)
        try? JSONEncoder().encode(supervisedECIDs.sorted()).write(to: Self.supervisedURL, options: .atomic)
    }

    // MARK: Actions

    /// Runs blocking cfgutil work off the main thread, with a status line.
    func perform<T: Sendable>(_ message: String, _ work: @escaping @Sendable () throws -> T) async -> T? {
        busy = message
        defer { busy = nil }
        do {
            return try await Task.detached(operation: work).value
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func createIdentity() async {
        let identity = self.identity
        _ = await perform("Creating supervision identity…") { try identity.generate() }
        hasIdentity = identity.exists
    }

    func backUpIdentity(to url: URL, password: String) async throws {
        let identity = self.identity
        try await Task.detached { try identity.exportBackup(to: url, password: password) }.value
        identityBackedUp = true
    }

    func restoreIdentity(from url: URL, password: String) async throws {
        let identity = self.identity
        try await Task.detached { try identity.restore(from: url, password: password) }.value
        hasIdentity = true
        identityBackedUp = true
        checkedECIDs = []
        await refreshDevice()
    }

    func supervise(forbidPairing: Bool) async -> Bool {
        let cfgutil = self.cfgutil
        guard await perform("Activating iPhone…", { try cfgutil.activate() }) != nil else { return false }
        let ok = await perform("Supervising iPhone…") {
            try cfgutil.prepare(organization: "Stasis", forbidPairing: forbidPairing)
        } != nil
        await refreshDevice()
        if ok, let device { recordSupervised(device.ecid) }
        return ok
    }

    /// Sends the Mac's arrangement only when it changed here, so applying other edits
    /// doesn't undo how the user has arranged the phone since.
    private var arrangementChanged: Bool {
        device?.stasisProfiles.isEmpty ?? true || ProfileBuilder.layout(for: config) != lastApplied.flatMap(ProfileBuilder.layout(for:))
    }

    @discardableResult
    func apply(deferSummary: Bool = false) async -> Bool {
        let cfgutil = self.cfgutil, config = self.config, arrange = arrangementChanged
        guard let (code, name) = await perform("Locking iPhone…", {
            let result = try Applier.apply(config, with: cfgutil, arrange: arrange)
            return (result.build.emergencyCode, result.device.name)
        }) else { return false }
        lastApplied = config
        save(config, to: Self.appliedURL)
        saveEmergencyCode(code)
        let summary = LockedSummary(emergencyCode: code, deviceName: name)
        if deferSummary { pendingLockedSummary = summary } else { lockedSummary = summary }
        await refreshDevice()
        return true
    }

    /// Kept apps that come from the App Store (built-ins and unreleased Stasis apps don't).
    var storeApps: [String] {
        guard config.mode == .keep else { return [] }
        return config.apps.filter(Catalog.isDownload)
    }

    func missingApps() async -> [String] {
        let installed = await installedApps()
        return storeApps.filter { !installed.contains($0) }
    }

    /// Lets the App Store back in so new apps can be installed (see `openedForInstalls`).
    /// The final `apply()` closes it again.
    @discardableResult
    func openForInstalls() async -> Bool {
        let cfgutil = self.cfgutil, open = config.openedForInstalls()
        let ok = await perform("Opening the App Store…") { _ = try Applier.apply(open, with: cfgutil, arrange: false) } != nil
        await refreshDevice()
        return ok
    }

    /// Removes every Stasis limit. The phone stays linked, so locking again needs no erase.
    @discardableResult
    func release() async -> Bool {
        let cfgutil = self.cfgutil
        let ok = await perform("Removing limits…") { _ = try Applier.release(with: cfgutil) } != nil
        if ok {
            lastApplied = nil
            try? FileManager.default.removeItem(at: Self.appliedURL)
            saveEmergencyCode(nil)
        }
        await refreshDevice()
        return ok
    }

    /// Drops a phone that's no longer ours (erased, here or on the phone).
    func forget(_ ecid: String) {
        supervisedECIDs.remove(ecid)
        checkedECIDs.remove(ecid)
        try? JSONEncoder().encode(supervisedECIDs.sorted()).write(to: Self.supervisedURL, options: .atomic)
        lastApplied = nil
        try? FileManager.default.removeItem(at: Self.appliedURL)
    }

    /// Keeps the temporary "Get …" icons matching the apps still to install; removes them when none are left.
    /// Returns false when the update didn't happen, so callers try again on their next pass.
    /// A locked or busy phone isn't an error here, just a wait: `phoneWait` says what to do.
    /// Never runs alongside other phone work, so it can't put the icons back while locking removes them.
    @discardableResult
    func updateSetupIcons(_ apps: [ProfileBuilder.SetupApp]) async -> Bool {
        guard busy == nil else { return false }
        let cfgutil = self.cfgutil
        let work: @Sendable () throws -> Void
        if apps.isEmpty {
            guard device?.profiles.contains(where: { $0.identifier == ProfileBuilder.setupID }) == true else { return true }
            work = { try cfgutil.remove([ProfileBuilder.setupID]) }
        } else {
            let profile = ProfileBuilder.setupProfile(apps)
            let url = FileManager.default.temporaryDirectory.appending(path: profile.filename)
            guard (try? profile.data().write(to: url)) != nil else { return false }
            work = {
                defer { try? FileManager.default.removeItem(at: url) }
                try cfgutil.install([url])
            }
        }
        busy = apps.isEmpty ? "Tidying the home screen…" : "Updating the Get icons…"
        defer { busy = nil }
        do {
            try await Task.detached(operation: work).value
            phoneWait = nil
        } catch CfgutilError.phoneLocked {
            phoneWait = .locked
            return false
        } catch CfgutilError.deviceBusy {
            phoneWait = .busy
            return false
        } catch {
            self.error = error.localizedDescription
            return false
        }
        await refreshDevice()
        return true
    }

    func installedApps() async -> Set<String> {
        let cfgutil = self.cfgutil
        return Set((try? await Task.detached { try cfgutil.installedApps() }.value) ?? [])
    }

    // MARK: Home screen editing

    var layout: ProfileBuilder.Layout? { ProfileBuilder.layout(for: config) }

    /// Moves an app on the home screen. The layout is written out in full so the phone matches the preview.
    func move(_ app: String, to slot: ProfileBuilder.Slot) {
        if let updated = ProfileBuilder.moving(app, to: slot, in: config) {
            config.homeScreen = updated
        }
    }

    func setDockOnly(_ on: Bool) {
        var home = config.homeScreen ?? HomeScreen(dock: Array(ProfileBuilder.visibleApps(for: config).prefix(4)))
        home.dockOnly = on
        config.homeScreen = home
    }

    // MARK: Apps

    func setKept(_ app: String, _ kept: Bool) {
        if kept {
            if !config.apps.contains(app) { config.apps.append(app) }
        } else {
            config.apps.removeAll { $0 == app }
            if var home = config.homeScreen {
                home.dock.removeAll { $0 == app }
                home.pages = home.pages.map { $0.filter { $0 != app } }
                config.homeScreen = home
            }
        }
    }

    /// The app list means the opposite in each mode, so switching starts it fresh.
    func setMode(_ mode: StasisConfig.Mode) {
        guard mode != config.mode else { return }
        config.mode = mode
        config.apps = mode == .keep ? [Catalog.phone, Catalog.messages] : []
        config.homeScreen = nil
    }

    func useBundle(_ bundle: StasisConfig) {
        var next = bundle
        next.touches.lockScreenFootnote = config.touches.lockScreenFootnote
        config = next
    }

    func revertChanges() {
        guard let lastApplied else { return }
        config = lastApplied
    }

    func importConfig(from url: URL) {
        do {
            config = try StasisConfig.load(from: url)
            notice = "Imported “\(config.name)”."
        } catch {
            self.error = "Couldn’t open \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    func exportConfig(to url: URL) {
        do {
            try config.encoded().write(to: url, options: .atomic)
            notice = "Exported “\(config.name)”."
        } catch {
            self.error = "Couldn’t save \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    func diagnosticsReport() async -> String {
        let info = Bundle.main.infoDictionary
        let shortVersion = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let buildVersion = info?["CFBundleVersion"] as? String ?? "dev"
        let cfgutil = self.cfgutil
        let cfgVersion = await Task.detached { cfgutil.version() }.value ?? (toolsInstalled ? "installed (unknown version)" : "not installed")
        var lines = [
            "Stasis \(shortVersion) (\(buildVersion))",
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "cfgutil: \(cfgVersion)",
            "Identity: \(hasIdentity ? "present" : "missing") (backed up: \(identityBackedUp ? "yes" : "no"))",
            "Config: mode=\(config.mode.rawValue), apps=\(config.apps.count), web=\(config.web.level.rawValue), emergencyAccess=\(config.web.emergencyAccess)",
        ]
        if multipleDevices {
            lines.append("Device: multiple Apple devices connected")
        } else if let device {
            let profiles = device.stasisProfiles.map(\.identifier).joined(separator: ", ")
            lines.append(
                "Device: iOS \(device.osVersion), activated=\(device.isActivated), supervised=\(device.isSupervised), "
                + "org=\(device.organization ?? "none"), ours=\(isOurs(device)), pairingProhibited=\(device.pairingProhibited), "
                + "stasisProfiles=[\(profiles)]")
        } else {
            lines.append("Device: none connected")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Storage

    static let folder: URL = {
        let url = URL.applicationSupportDirectory.appending(path: "Stasis", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    static let currentURL = folder.appending(path: "Current.stasis")
    static let appliedURL = folder.appending(path: "Applied.stasis")
    static let supervisedURL = folder.appending(path: "Supervised.json")

    private func save(_ config: StasisConfig, to url: URL) {
        try? config.encoded().write(to: url, options: .atomic)
    }

    static let emergencyCodeURL = Identity.directory.appending(path: "emergency-code.txt")

    private func saveEmergencyCode(_ code: String?) {
        savedEmergencyCode = code
        let file = Self.emergencyCodeURL
        guard let code else {
            savedEmergencyCodeDate = nil
            try? FileManager.default.removeItem(at: file)
            return
        }
        let folder = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        _ = FileManager.default.createFile(
            atPath: file.path, contents: Data((code + "\n").utf8), attributes: [.posixPermissions: 0o600])
        savedEmergencyCodeDate = Date()
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
