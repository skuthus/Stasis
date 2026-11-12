import Foundation
import Observation
import StasisKit

/// Everything the window shows: the config being designed and the connected iPhone.
@MainActor @Observable
final class AppModel {
    var config: StasisConfig { didSet { save(config, to: Self.currentURL) } }
    private(set) var lastApplied: StasisConfig?

    private(set) var device: Device?
    private(set) var busy: String?
    var error: String?
    /// Shown after a successful lock.
    var lockedSummary: LockedSummary?

    let identity = Identity.standard
    private var monitor: Task<Void, Never>?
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
    }

    var hasChanges: Bool { config != lastApplied || (device?.stasisProfiles.isEmpty ?? true) }

    var cfgutil: Cfgutil { Cfgutil(identity: identity.exists ? identity : nil) }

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
        guard Cfgutil.isInstalled, busy == nil else { return }
        let cfgutil = self.cfgutil
        let ecids = (try? await Task.detached { try cfgutil.connectedECIDs() }.value) ?? []
        if ecids != lastECIDs {
            lastECIDs = ecids
            await refreshDevice()
        }
    }

    func refreshDevice() async {
        guard Cfgutil.isInstalled else { device = nil; return }
        let cfgutil = self.cfgutil, canPair = identity.exists
        device = try? await Task.detached {
            let device = try cfgutil.device()
            // A phone that only pairs with its supervisor refuses us until we pair with the identity.
            guard device?.pairingProhibited == true, canPair else { return device }
            try cfgutil.pair()
            return try cfgutil.device()
        }.value
    }

    // MARK: Actions

    /// Runs blocking cfgutil work off the main thread, with a status line.
    func perform<T: Sendable>(_ message: String, _ work: @escaping @Sendable () throws -> T) async -> T? {
        busy = message
        defer { busy = nil }
        do {
            return try await Task.detached(operation: work).value
        } catch {
            self.error = String(describing: error)
            return nil
        }
    }

    func createIdentity() async {
        let identity = self.identity
        _ = await perform("Creating supervision identity…") { try identity.generate() }
    }

    func supervise(forbidPairing: Bool) async -> Bool {
        let cfgutil = self.cfgutil
        guard await perform("Activating iPhone…", { try cfgutil.activate() }) != nil else { return false }
        let ok = await perform("Supervising iPhone…") {
            try cfgutil.prepare(organization: "Stasis", forbidPairing: forbidPairing)
        } != nil
        await refreshDevice()
        if ok, let device {
            supervisedECIDs.insert(device.ecid)
            try? JSONEncoder().encode(supervisedECIDs.sorted()).write(to: Self.supervisedURL, options: .atomic)
        }
        return ok
    }

    /// Sends the Mac's arrangement only when it changed here, so applying other edits
    /// doesn't undo how the user has arranged the phone since.
    private var arrangementChanged: Bool {
        device?.stasisProfiles.isEmpty ?? true || ProfileBuilder.layout(for: config) != lastApplied.flatMap(ProfileBuilder.layout(for:))
    }

    func apply() async {
        let cfgutil = self.cfgutil, config = self.config, arrange = arrangementChanged
        guard let (code, name) = await perform("Locking iPhone…", {
            let result = try Applier.apply(config, with: cfgutil, arrange: arrange)
            return (result.build.emergencyCode, result.device.name)
        }) else { return }
        lastApplied = config
        save(config, to: Self.appliedURL)
        if let code { saveEmergencyCode(code) }
        lockedSummary = LockedSummary(emergencyCode: code, deviceName: name)
        await refreshDevice()
    }

    /// App Store apps in the config that aren't on the phone yet.
    var storeApps: [String] {
        guard config.mode == .keep else { return [] }
        let builtIn = Set(Catalog.builtIns.map(\.bundleID))
        return config.apps.filter { !builtIn.contains($0) }
    }

    func missingApps() async -> [String] {
        let installed = await installedApps()
        return storeApps.filter { !installed.contains($0) }
    }

    /// Lets the App Store back in so new apps can be installed (see `openedForInstalls`).
    /// The final `apply()` closes it again.
    func openForInstalls() async {
        let cfgutil = self.cfgutil, open = config.openedForInstalls()
        _ = await perform("Opening the App Store…") { _ = try Applier.apply(open, with: cfgutil, arrange: false) }
        await refreshDevice()
    }

    func release() async {
        let cfgutil = self.cfgutil
        _ = await perform("Releasing iPhone…") { try Applier.release(with: cfgutil) }
        lastApplied = nil
        try? FileManager.default.removeItem(at: Self.appliedURL)
        await refreshDevice()
    }

    /// Keeps the temporary "Get …" icons matching the apps still to install; removes them when none are left.
    func updateSetupIcons(_ apps: [ProfileBuilder.SetupApp]) async {
        let cfgutil = self.cfgutil
        if apps.isEmpty {
            guard device?.profiles.contains(where: { $0.identifier == ProfileBuilder.setupID }) == true else { return }
            _ = await perform("Tidying the home screen…") { try cfgutil.remove([ProfileBuilder.setupID]) }
        } else {
            let profile = ProfileBuilder.setupProfile(apps)
            let url = FileManager.default.temporaryDirectory.appending(path: profile.filename)
            guard (try? profile.data().write(to: url)) != nil else { return }
            _ = await perform("Adding App Store shortcuts…") {
                defer { try? FileManager.default.removeItem(at: url) }
                try cfgutil.install([url])
            }
        }
        await refreshDevice()
    }

    func installedApps() async -> Set<String> {
        let cfgutil = self.cfgutil
        return Set((try? await Task.detached { try cfgutil.installedApps() }.value) ?? [])
    }

    // MARK: Home screen editing

    var layout: ProfileBuilder.Layout? { ProfileBuilder.layout(for: config) }

    enum Slot: Equatable {
        case dock(Int)
        case page(Int, Int)
        case endOfPage(Int)
        case endOfDock
    }

    /// Moves an app on the home screen. The layout is written out in full so the phone matches the preview.
    func move(_ app: String, to slot: Slot) {
        guard let layout else { return }
        func apps(_ icons: [ProfileBuilder.Icon]) -> [String] {
            icons.flatMap { icon -> [String] in
                switch icon {
                case .app(let id): [id]
                case .folder(_, let ids): ids
                }
            }
        }
        var dock = apps(layout.dock)
        var pages = layout.pages.map(apps)
        if config.homeScreen?.dockOnly == true { pages = [pages.flatMap { $0 }] }
        dock.removeAll { $0 == app }
        for i in pages.indices { pages[i].removeAll { $0 == app } }
        if pages.isEmpty { pages = [[]] }

        switch slot {
        case .dock(let i): dock.insert(app, at: min(i, dock.count))
        case .endOfDock: dock.append(app)
        case .page(let p, let i):
            let p = min(p, pages.count - 1)
            pages[p].insert(app, at: min(i, pages[p].count))
        case .endOfPage(let p): pages[min(p, pages.count - 1)].append(app)
        }
        if dock.count > 4 { pages[0].insert(contentsOf: dock[4...], at: 0); dock = Array(dock.prefix(4)) }
        config.homeScreen = HomeScreen(dock: dock, pages: pages.filter { !$0.isEmpty }, dockOnly: config.homeScreen?.dockOnly ?? false)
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

    private func saveEmergencyCode(_ code: String) {
        let file = Identity.directory.appending(path: "emergency-code.txt")
        try? (code + "\n").write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
