import Foundation

/// Curated starting configs shipped with Stasis.
public enum Bundles {
    public struct Entry: Sendable {
        public let id: String
        public let config: StasisConfig
    }

    /// Inside an .app the resource bundle sits in Contents/Resources, where `Bundle.module` doesn't look.
    static let resources: Bundle = {
        let name = "Stasis_StasisKit.bundle"
        for base in [Bundle.main.resourceURL, Bundle.main.bundleURL] {
            if let url = base?.appending(path: name), FileManager.default.fileExists(atPath: url.path),
               let bundle = Bundle(url: url) { return bundle }
        }
        return Bundle.module
    }()

    static let order = ["most-minimal", "essentials", "productivity", "no-social-media"]

    private static let loaded: Result<[Entry], any Error> = Result {
        try order.compactMap { id in
            try resources.url(forResource: id, withExtension: "stasis", subdirectory: "Bundles")
                .map { Entry(id: id, config: try StasisConfig.load(from: $0)) }
        }
    }

    public static func all() throws -> [Entry] {
        try loaded.get()
    }

    public static func named(_ id: String) throws -> StasisConfig? {
        try all().first { $0.id == id }?.config
    }
}
