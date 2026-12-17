import Foundation

public struct ApplyResult {
    public let device: Device
    public let build: BuildResult
    public let installed: [String]
    public let removed: [String]
    public let arranged: Bool
}

/// Puts a config on the connected, supervised iPhone: installs Core (and Web) and removes any
/// other Stasis profile, so applying again always leaves exactly what the config describes.
/// With `arrange`, it also sends the config's home screen as a starting arrangement; leave it off
/// to keep however the user has arranged the phone since.
public enum Applier {
    public static func apply(_ config: StasisConfig, with cfgutil: Cfgutil, arrange: Bool = true) throws -> ApplyResult {
        var device = try cfgutil.requireDevice()
        var targeted = cfgutil
        targeted.ecid = device.ecid
        if device.pairingProhibited {
            try targeted.pair()
            device = try targeted.requireDevice()
        }
        guard device.isSupervised else { throw ApplyError.notSupervised(device.name) }

        let installedApps = config.mode == .remove && config.touches.quietBadges
            ? ((try? targeted.installedApps()) ?? []) : []
        let build = ProfileBuilder.build(config, installedApps: installedApps)
        let folder = FileManager.default.temporaryDirectory.appending(path: "stasis-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let urls = try build.profiles.map { profile in
            let url = folder.appending(path: profile.filename)
            try profile.data().write(to: url)
            return url
        }

        let wanted = Set(build.profiles.map(\.identifier))
        let stale = device.stasisProfiles.map(\.identifier).filter { !wanted.contains($0) }
        try targeted.remove(stale)
        try targeted.install(urls)

        var arranged = false
        if arrange, let home = build.homeScreen {
            let file = folder.appending(path: "layout.json")
            try home.iconLayoutJSON().write(to: file)
            try targeted.setIconLayout(file)
            arranged = true
        }
        return ApplyResult(
            device: device, build: build, installed: build.profiles.map(\.displayName), removed: stale, arranged: arranged)
    }

    /// Removes every Stasis profile, restoring the full phone.
    public static func release(with cfgutil: Cfgutil) throws -> [String] {
        var device = try cfgutil.requireDevice()
        var targeted = cfgutil
        targeted.ecid = device.ecid
        if device.pairingProhibited {
            try targeted.pair()
            device = try targeted.requireDevice()
        }
        let ids = device.stasisProfiles.map(\.identifier)
        try targeted.remove(ids)
        return ids
    }
}

public enum ApplyError: Error, LocalizedError, CustomStringConvertible {
    case notSupervised(String)

    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .notSupervised(let name): "\(name) isn't supervised yet. Set it up with Stasis first."
        }
    }
}
