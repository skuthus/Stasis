import Foundation

/// A user's Stasis setup, saved as a `.stasis` JSON file.
public struct StasisConfig: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable {
        /// Only `apps` stay; everything else is hidden (app allowlist).
        case keep
        /// `apps` are hidden; everything else stays (app blocklist). The App Store is locked.
        case remove
    }

    public var version: Int
    public var name: String
    public var mode: Mode
    /// Bundle IDs: kept apps in `keep` mode, removed apps in `remove` mode.
    public var apps: [String]
    public var homeScreen: HomeScreen?
    public var web: Web
    public var touches: Touches

    public init(
        name: String, mode: Mode, apps: [String], homeScreen: HomeScreen? = nil,
        web: Web = Web(), touches: Touches = Touches()
    ) {
        self.version = 1
        self.name = name
        self.mode = mode
        self.apps = apps
        self.homeScreen = homeScreen
        self.web = web
        self.touches = touches
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        name = try c.decode(String.self, forKey: .name)
        mode = try c.decode(Mode.self, forKey: .mode)
        apps = try c.decode([String].self, forKey: .apps)
        homeScreen = try c.decodeIfPresent(HomeScreen.self, forKey: .homeScreen)
        web = try c.decodeIfPresent(Web.self, forKey: .web) ?? Web()
        touches = try c.decodeIfPresent(Touches.self, forKey: .touches) ?? Touches()
    }

    public static func load(from url: URL) throws -> StasisConfig {
        try JSONDecoder().decode(StasisConfig.self, from: Data(contentsOf: url))
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

public struct HomeScreen: Codable, Equatable, Sendable {
    public var dock: [String]
    public var pages: [[String]]
    /// Empty first page, Dock only; every other app goes in a folder on page two.
    public var dockOnly: Bool

    public init(dock: [String], pages: [[String]] = [], dockOnly: Bool = false) {
        self.dock = dock
        self.pages = pages
        self.dockOnly = dockOnly
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dock = try c.decodeIfPresent([String].self, forKey: .dock) ?? []
        pages = try c.decodeIfPresent([[String]].self, forKey: .pages) ?? []
        dockOnly = try c.decodeIfPresent(Bool.self, forKey: .dockOnly) ?? false
    }
}

public struct Web: Codable, Equatable, Sendable {
    public enum Level: String, Codable, Sendable, CaseIterable {
        /// Safari off; in-app browsers limited to `sites`.
        case off
        /// Safari on, limited to `sites`.
        case allowedSites
        /// Safari on, `blocked` sites and adult content filtered.
        case filtered
        /// No web restrictions.
        case open
    }

    public var level: Level
    /// Allowed sites for `off` and `allowedSites` (URLs, e.g. "https://www.example.com/").
    public var sites: [String]
    /// Blocked sites for `filtered` (domains or URLs).
    public var blocked: [String]
    /// Web profile removable on the phone with the printed emergency code.
    public var emergencyAccess: Bool

    public init(level: Level = .off, sites: [String] = [], blocked: [String] = [], emergencyAccess: Bool = true) {
        self.level = level
        self.sites = sites
        self.blocked = blocked
        self.emergencyAccess = emergencyAccess
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = try c.decodeIfPresent(Level.self, forKey: .level) ?? .off
        sites = try c.decodeIfPresent([String].self, forKey: .sites) ?? []
        blocked = try c.decodeIfPresent([String].self, forKey: .blocked) ?? []
        emergencyAccess = try c.decodeIfPresent(Bool.self, forKey: .emergencyAccess) ?? true
    }
}

public struct Touches: Codable, Equatable, Sendable {
    /// Short line shown at the bottom of the lock screen.
    public var lockScreenFootnote: String?
    /// Badges off for everything except Phone, Messages, and FaceTime.
    public var quietBadges: Bool

    public init(lockScreenFootnote: String? = nil, quietBadges: Bool = true) {
        self.lockScreenFootnote = lockScreenFootnote
        self.quietBadges = quietBadges
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lockScreenFootnote = try c.decodeIfPresent(String.self, forKey: .lockScreenFootnote)
        quietBadges = try c.decodeIfPresent(Bool.self, forKey: .quietBadges) ?? true
    }
}

extension StasisConfig {
    static let appStorePages = "https://apps.apple.com/"

    /// The config while App Store apps are installed on a locked phone: the App Store is allowed, and
    /// Safari can open App Store pages, because the "Get" shortcuts hand their link to Safari first.
    /// Everything else stays as configured; applying the real config closes it all again.
    public func openedForInstalls() -> StasisConfig {
        var config = self
        if config.mode == .keep, !config.apps.contains(Catalog.appStore) { config.apps.append(Catalog.appStore) }
        switch config.web.level {
        case .off, .allowedSites:
            config.web.level = .allowedSites
            if !config.web.sites.contains(Self.appStorePages) { config.web.sites.append(Self.appStorePages) }
        case .filtered:
            config.web.blocked.removeAll { $0.contains("apps.apple.com") }
        case .open:
            break
        }
        return config
    }
}
