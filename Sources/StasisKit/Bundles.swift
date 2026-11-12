import Foundation

/// Curated starting configs shipped with Stasis.
public enum Bundles {
    public struct Entry: Sendable {
        public let id: String
        public let config: StasisConfig
    }

    static let order = ["most-minimal", "essentials", "productivity", "no-social-media"]

    public static func all() throws -> [Entry] {
        try order.compactMap { id in
            try Bundle.module.url(forResource: id, withExtension: "stasis", subdirectory: "Bundles")
                .map { Entry(id: id, config: try StasisConfig.load(from: $0)) }
        }
    }

    public static func named(_ id: String) throws -> StasisConfig? {
        try all().first { $0.id == id }?.config
    }
}
