import Foundation

/// The supervision identity: certificate and PKCS#1 private key, both DER.
public struct Identity: Sendable {
    public var certificate: URL
    public var privateKey: URL

    public init(certificate: URL, privateKey: URL) {
        self.certificate = certificate
        self.privateKey = privateKey
    }

    public static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".stasis", directoryHint: .isDirectory)
    }

    public static var standard: Identity {
        Identity(
            certificate: directory.appending(path: "stasis.cert.der"),
            privateKey: directory.appending(path: "stasis.key.der"))
    }

    public var exists: Bool {
        FileManager.default.fileExists(atPath: certificate.path) && FileManager.default.fileExists(atPath: privateKey.path)
    }
}

public struct Device: Sendable {
    public let ecid: String
    public let name: String
    public let osVersion: String
    public let isSupervised: Bool
    public let organization: String?
    public let profiles: [(identifier: String, name: String)]
}

public enum CfgutilError: Error, CustomStringConvertible {
    case notInstalled
    case failed(String)
    case noDevice

    public var description: String {
        switch self {
        case .notInstalled:
            "cfgutil not found. In Apple Configurator, choose Apple Configurator > Install Automation Tools."
        case .failed(let output): output
        case .noDevice: "No iPhone connected. Plug it in, unlock it, and tap Trust if asked."
        }
    }
}

/// Thin wrapper over Apple Configurator's command-line tool.
public struct Cfgutil: Sendable {
    public var executable = URL(filePath: "/usr/local/bin/cfgutil")
    public var identity: Identity?

    public init(identity: Identity? = nil) {
        self.identity = identity
    }

    public func device() throws -> Device {
        let output = try json(["get", "name", "firmwareVersion", "isSupervised", "organizationName", "configurationProfiles"])
        guard let (ecid, info) = (output["Output"] as? [String: Any])?
            .first(where: { $0.key != "Errors" }),
            let info = info as? [String: Any]
        else { throw CfgutilError.noDevice }
        let profiles = (info["configurationProfiles"] as? [[String: Any]] ?? []).map {
            (identifier: $0["identifier"] as? String ?? "", name: $0["displayName"] as? String ?? "")
        }
        return Device(
            ecid: ecid, name: info["name"] as? String ?? "iPhone",
            osVersion: info["firmwareVersion"] as? String ?? "?",
            isSupervised: info["isSupervised"] as? Bool ?? false,
            organization: info["organizationName"] as? String,
            profiles: profiles)
    }

    public func install(_ profiles: [URL]) throws {
        try run(["install-profile"] + profiles.map(\.path), needsIdentity: true)
    }

    public func remove(_ identifiers: [String]) throws {
        guard !identifiers.isEmpty else { return }
        try run(["remove-profile"] + identifiers, needsIdentity: true)
    }

    // MARK: Plumbing

    /// `cfgutil get` exits non-zero even on success, so trust the JSON, not the exit status.
    func json(_ arguments: [String]) throws -> [String: Any] {
        let data = try run(["--format", "JSON"] + arguments, needsIdentity: false, checkStatus: false)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CfgutilError.noDevice
        }
        if object["Type"] as? String == "Error" { throw CfgutilError.noDevice }
        return object
    }

    @discardableResult
    func run(_ arguments: [String], needsIdentity: Bool, checkStatus: Bool = true) throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw CfgutilError.notInstalled }
        var args = arguments
        if needsIdentity, let identity {
            args = ["-C", identity.certificate.path, "-K", identity.privateKey.path] + args
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = args
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 || !checkStatus else {
            let text = String(decoding: errData + data, as: UTF8.self)
            let message = text.split(separator: "\n").first { $0.contains("error:") }.map(String.init) ?? text
            throw CfgutilError.failed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return data
    }
}
