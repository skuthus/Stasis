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

    public var description: String {
        switch self {
        case .notInstalled:
            "cfgutil not found. In Apple Configurator, choose Apple Configurator > Install Automation Tools."
        case .failed(let output): output
        case .noDevice: "No iPhone connected. Plug it in, unlock it, and tap Trust if asked."
        case .needsIdentity: "No supervision identity."
        }
    }
}

/// Thin wrapper over Apple Configurator's command-line tool.
public struct Cfgutil: Sendable {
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
    public func prepare(organization: String, forbidPairing: Bool, language: String = "en", locale: String = "en_US") throws {
        guard let identity else { throw CfgutilError.needsIdentity }
        var args = [
            "--timeout", "120", "prepare", "--supervised", "--name", organization,
            "--host-cert", identity.certificate.path, "--skip-all", "--language", language, "--locale", locale,
        ]
        if forbidPairing { args.append("--forbid-pairing") }
        try run(args, needsIdentity: true)
        try pair()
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
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 || !checkStatus else {
            let text = String(decoding: data, as: UTF8.self)
            let message = text.split(separator: "\n").first { $0.contains("error:") }.map(String.init) ?? text
            throw CfgutilError.failed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return data
    }
}
