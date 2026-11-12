import Foundation

public struct ApplyResult {
    public let device: Device
    public let build: BuildResult
    public let installed: [String]
    public let removed: [String]
}

/// Puts a config on the connected, supervised iPhone: installs Core (and Web) and removes any
/// other Stasis profile, so applying again always leaves exactly what the config describes.
public enum Applier {
    public static func apply(_ config: StasisConfig, with cfgutil: Cfgutil) throws -> ApplyResult {
        let device = try cfgutil.requireDevice()
        guard device.isSupervised else { throw ApplyError.notSupervised(device.name) }

        let build = ProfileBuilder.build(config)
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
        try cfgutil.remove(stale)
        try cfgutil.install(urls)
        return ApplyResult(device: device, build: build, installed: build.profiles.map(\.displayName), removed: stale)
    }

    /// Removes every Stasis profile, restoring the full phone.
    public static func release(with cfgutil: Cfgutil) throws -> [String] {
        let ids = try cfgutil.requireDevice().stasisProfiles.map(\.identifier)
        try cfgutil.remove(ids)
        return ids
    }
}

public enum ApplyError: Error, CustomStringConvertible {
    case notSupervised(String)

    public var description: String {
        switch self {
        case .notSupervised(let name): "\(name) isn't supervised yet. Set it up with Stasis first."
        }
    }
}
