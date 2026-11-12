import Foundation

public struct Device: Sendable, Equatable {
    public struct InstalledProfile: Sendable, Equatable {
        public let identifier: String
        public let name: String
    }

    public let ecid: String
    public let name: String
    public let osVersion: String
    public let isActivated: Bool
    public let isSupervised: Bool
    public let organization: String?
    public let profiles: [InstalledProfile]
    /// The phone only pairs with its supervising Mac (`--forbid-pairing`) and this Mac isn't paired yet.
    /// Fix with `pair()` using the identity; until then other fields read as defaults.
    public let pairingProhibited: Bool

    public var stasisProfiles: [InstalledProfile] {
        profiles.filter { $0.identifier.hasPrefix(ProfileBuilder.prefix + ".") }
    }
}

public enum CfgutilError: Error, CustomStringConvertible {
    case notInstalled
    case failed(String)
    case noDevice
    case needsIdentity
    /// The phone answered "NotNow": it's locked, and profiles only install while it's unlocked.
    case phoneLocked
    /// Another app, usually Apple Configurator, has the phone open. It clears when that app lets go.
    case deviceBusy

    public var description: String {
        switch self {
        case .notInstalled:
            "cfgutil not found. In Apple Configurator, choose Apple Configurator > Install Automation Tools."
        case .failed(let output): output
        case .noDevice: "No iPhone connected. Plug it in, unlock it, and tap Trust if asked."
        case .needsIdentity: "No supervision identity."
        case .phoneLocked: "Your iPhone is locked. Unlock it, and keep it unlocked while Stasis works."
        case .deviceBusy: "Another app is using your iPhone. Quit Apple Configurator, then try again."
        }
    }
}

/// Thin wrapper over Apple Configurator's command-line tool.
public struct Cfgutil: Sendable {
    private static let turn = NSLock()
    public static let defaultExecutable = URL(filePath: "/usr/local/bin/cfgutil")

    public var executable = defaultExecutable
    public var identity: Identity?

    public init(identity: Identity? = nil) {
        self.identity = identity
    }

    public static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: defaultExecutable.path)
    }

    /// The connected iPhone, or nil when none is attached.
    public func device() throws -> Device? {
        let output = try json([
            "get", "name", "firmwareVersion", "activationState", "isSupervised", "organizationName",
            "configurationProfiles",
        ])
        let devices = output["Output"] as? [String: Any]
        guard let (ecid, info) = devices?.first(where: { $0.key != "Errors" }),
              let info = info as? [String: Any]
        else { return nil }
        let errors = ((devices?["Errors"] as? [String: Any])?[ecid] as? [String: Any]) ?? [:]
        let prohibited = errors.values.contains {
            (($0 as? [String: Any])?["Message"] as? String)?.contains("Pairing is prohibited") == true
        }
        let profiles = (info["configurationProfiles"] as? [[String: Any]] ?? []).map {
            Device.InstalledProfile(
                identifier: $0["identifier"] as? String ?? "", name: $0["displayName"] as? String ?? "")
        }
        return Device(
            ecid: ecid, name: info["name"] as? String ?? "iPhone",
            osVersion: info["firmwareVersion"] as? String ?? "?",
            isActivated: (info["activationState"] as? String).map { $0 != "Unactivated" } ?? true,
            isSupervised: info["isSupervised"] as? Bool ?? false,
            organization: info["organizationName"] as? String,
            profiles: profiles,
            pairingProhibited: prohibited)
    }

    /// Pairs as the supervising Mac. Needed after `prepare --forbid-pairing`: plain pairing is refused.
    public func pair() throws {
        try run(["pair"], needsIdentity: true)
    }

    /// ECIDs of attached phones. About a second, versus 3-5 for `device()`, so it's the one to poll.
    public func connectedECIDs() throws -> [String] {
        (try json(["list"])["Devices"] as? [String]) ?? []
    }

    /// Bundle IDs of apps installed from the App Store (built-ins aren't listed).
    public func installedApps() throws -> [String] {
        let output = try json(["get", "installedApps"])
        guard let info = (output["Output"] as? [String: Any])?.first(where: { $0.key != "Errors" })?.value as? [String: Any]
        else { return [] }
        return (info["installedApps"] as? [Any] ?? []).compactMap { item in
            if let id = item as? String { return id }
            let dict = item as? [String: Any]
            return (dict?["bundleIdentifier"] ?? dict?["CFBundleIdentifier"] ?? dict?["bundleID"]) as? String
        }
    }

    public func requireDevice() throws -> Device {
        guard let device = try device() else { throw CfgutilError.noDevice }
        return device
    }

    public func install(_ profiles: [URL]) throws {
        try run(["install-profile"] + profiles.map(\.path), needsIdentity: true)
    }

    /// Arranges the home screen without locking it; the user can rearrange freely afterwards.
    public func setIconLayout(_ file: URL) throws {
        try run(["set-icon-layout", file.path], needsIdentity: true)
    }

    public func remove(_ identifiers: [String]) throws {
        guard !identifiers.isEmpty else { return }
        try run(["remove-profile"] + identifiers, needsIdentity: true)
    }

    /// Activates a freshly erased phone. `prepare` stalls silently without this (M1 finding).
    public func activate() throws {
        try run(["--timeout", "120", "activate"], needsIdentity: false)
    }

    /// Supervises a freshly erased, activated phone with this identity and skips Setup Assistant.
    /// `forbidPairing` stops the phone trusting any other computer, which is what actually
    /// protects the profiles: removal needs only a trusted pairing, not the identity.
    /// Setup Assistant screens left for the person after `prepare`.
    public enum SetupScreens: Sendable {
        /// Skip every screen (a phone with nothing to restore).
        case none
        /// Keep what a person's own iPhone needs: Wi-Fi, passcode and Face ID, Apple Account,
        /// SIM and phone number, iMessage, location, and keeping an Apple Watch paired.
        /// Restoring a backup is skipped: a Stasis phone starts empty, with only what was chosen.
        case essentials
    }

    /// Screens skipped for `.essentials`: tours, appearance, restoring, and things Stasis already decides.
    /// Language and region come from this Mac instead of their screens.
    static let skippedForEssentials = [
        "accessibility-appearance", "action-button", "android", "app-store", "appearance", "apple-intelligence",
        "applepay", "camera-controls", "device-features-tour", "diagnostics", "dictation-setup", "feature-highlights",
        "home-button", "intended-user", "keyboard-setup", "language", "liquid-glass", "multitasking",
        "preferred-language-setup", "privacy", "region", "restore", "restore-completed", "safety", "safety-and-handling",
        "screen-saver", "screentime", "siri", "software-update", "tap-to-setup", "terms-of-address", "true-tone",
        "tv-home-screen-sync", "tv-provider", "update-completed", "web-content-filtering", "welcome",
        "where-is-this-apple-tv", "zoom",
    ]

    /// This Mac's language and region, in the form cfgutil takes ("en", "en_US").
    public static var macLanguage: (language: String, locale: String) {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let locale = Locale.current.identifier.split(separator: "@").first.map(String.init) ?? "en_US"
        return (language, locale)
    }

    public func prepare(
        organization: String, forbidPairing: Bool, screens: SetupScreens = .essentials,
        language: String = macLanguage.language, locale: String = macLanguage.locale
    ) throws {
        guard let identity else { throw CfgutilError.needsIdentity }
        var args = [
            "--timeout", "120", "prepare", "--supervised", "--name", organization,
            "--host-cert", identity.certificate.path, "--language", language, "--locale", locale,
        ]
        switch screens {
        case .none: args.append("--skip-all")
        case .essentials: args += Self.skippedForEssentials.map { "--skip-\($0)" }
        }
        if forbidPairing { args.append("--forbid-pairing") }
        try run(args, needsIdentity: true)
        try pair()
    }

    /// Whether this Mac's identity supervises the connected phone. Only the supervisor installs
    /// silently, so it installs and removes a profile that changes nothing (App Clips are already off).
    public func supervisesDevice() throws -> Bool {
        let profile = ProfileBuilder.checkProfile()
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mobileconfig")
        try profile.data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try install([url])
        } catch CfgutilError.failed(let message) where message.contains("requires a supervision identity") {
            return false
        }
        try remove([profile.identifier])
        return true
    }

    // MARK: Plumbing

    /// `cfgutil get` exits non-zero even on success, so trust the JSON, not the exit status.
    func json(_ arguments: [String]) throws -> [String: Any] {
        let data = try run(["--format", "JSON"] + arguments, needsIdentity: false, checkStatus: false, mergeErrors: false)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["Type"] as? String != "Error"
        else { return [:] }
        return object
    }

    @discardableResult
    func run(_ arguments: [String], needsIdentity: Bool, checkStatus: Bool = true, mergeErrors: Bool = true) throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw CfgutilError.notInstalled }
        var args = arguments
        if needsIdentity {
            guard let identity else { throw CfgutilError.needsIdentity }
            args = ["-C", identity.certificate.path, "-K", identity.privateKey.path] + args
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = args
        // One pipe for both streams avoids a deadlock when the unread one fills up.
        let out = Pipe()
        process.standardOutput = out
        process.standardError = mergeErrors ? out : FileHandle.nullDevice
        // The phone serves one cfgutil at a time and refuses the rest as "already in use", so calls take turns.
        let data = try Self.turn.withLock {
            try process.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return data
        }
        guard process.terminationStatus == 0 || !checkStatus else {
            let text = String(decoding: data, as: UTF8.self)
            if text.contains("(NotNow)") { throw CfgutilError.phoneLocked }
            if text.contains("already in use") { throw CfgutilError.deviceBusy }
            let message = text.split(separator: "\n").first { $0.contains("error:") }.map(String.init) ?? text
            throw CfgutilError.failed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return data
    }
}
