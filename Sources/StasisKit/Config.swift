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

    /// True when this config matches a starter bundle apart from personal lock screen text and name.
    public func matchesBundle(_ bundle: StasisConfig) -> Bool {
        mode == bundle.mode
            && apps == bundle.apps
            && homeScreen == bundle.homeScreen
            && web == bundle.web
            && touches.quietBadges == bundle.touches.quietBadges
    }

    /// Human-readable summary of what changed compared to a previously applied config.
    public func changes(from previous: StasisConfig, appName: (String) -> String = Catalog.name(for:)) -> [String] {
        var lines: [String] = []
        if mode != previous.mode {
            lines.append(mode == .keep ? "Switched to “Keep only these”" : "Switched to “Remove these”")
        } else {
            let oldSet = Set(previous.apps), newSet = Set(apps)
            let added = apps.filter { !oldSet.contains($0) }.map(appName)
            let removed = previous.apps.filter { !newSet.contains($0) }.map(appName)
            if !added.isEmpty {
                let verb = mode == .keep ? "Keep" : "Remove"
                lines.append("\(verb) \(Self.summarizeNames(added))")
            }
            if !removed.isEmpty {
                let verb = mode == .keep ? "Hide" : "Restore"
                lines.append("\(verb) \(Self.summarizeNames(removed))")
            }
            if mode == .keep, added.isEmpty, removed.isEmpty,
               ProfileBuilder.layout(for: self) != ProfileBuilder.layout(for: previous) {
                lines.append("Home screen arrangement updated")
            }
        }
        if web.level != previous.web.level {
            lines.append("Web: \(Self.webLabel(previous.web.level)) → \(Self.webLabel(web.level))")
        } else {
            if web.sites != previous.web.sites { lines.append("Allowed sites updated") }
            if web.blocked != previous.web.blocked { lines.append("Blocked sites updated") }
        }
        if web.level != .open, web.emergencyAccess != previous.web.emergencyAccess {
            lines.append(web.emergencyAccess ? "Emergency web card enabled" : "Emergency web card turned off")
        }
        if touches.lockScreenFootnote != previous.touches.lockScreenFootnote {
            lines.append(touches.lockScreenFootnote == nil ? "Lock screen line cleared" : "Lock screen line updated")
        }
        if touches.quietBadges != previous.touches.quietBadges {
            lines.append(touches.quietBadges ? "Badges turned off" : "Badges turned on")
        }
        return lines
    }

    private static func summarizeNames(_ names: [String]) -> String {
        if names.count <= 3 { return names.joined(separator: ", ") }
        return "\(names.prefix(3).joined(separator: ", ")) and \(names.count - 3) more"
    }

    private static func webLabel(_ level: Web.Level) -> String {
        switch level {
        case .off: "Off"
        case .allowedSites: "Allowed sites"
        case .filtered: "Filtered"
        case .open: "Open"
        }
    }
}

/// Simple semantic version comparison for update checks (e.g. "0.2" < "0.3.0").
public struct AppVersion: Equatable, Comparable, Sendable {
    public let components: [Int]

    public init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        let core = stripped.split(separator: "-", maxSplits: 1).first.map(String.init) ?? stripped
        let parts = core.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty, parts.count == core.split(separator: ".").count else { return nil }
        self.components = parts
    }

    public static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        !(lhs < rhs) && !(rhs < lhs)
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for i in 0..<count {
            let l = i < lhs.components.count ? lhs.components[i] : 0
            let r = i < rhs.components.count ? rhs.components[i] : 0
            if l != r { return l < r }
        }
        return false
    }
}
