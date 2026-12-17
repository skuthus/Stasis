import Foundation

/// A generated configuration profile, ready to write as `.mobileconfig`.
public struct Profile {
    public let identifier: String
    public let displayName: String
    public let contents: [String: Any]

    public var filename: String { "\(identifier).mobileconfig" }

    public func data() throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: contents, format: .xml, options: 0)
    }
}

public struct BuildResult {
    public let profiles: [Profile]
    /// Code that removes the Web profile on the phone. Nil when there's no removable Web profile.
    public let emergencyCode: String?
    /// The home screen as it will appear: Dock, then pages (folders as "Folder:Name").
    public let layout: (dock: [String], pages: [[String]])?
    /// The starting arrangement Stasis sends with `set-icon-layout`. Nil in remove mode.
    public let homeScreen: ProfileBuilder.Layout?
    public let warnings: [String]
}

public enum ProfileBuilder {
    public static let prefix = "app.stasis"
    public static let coreID = "\(prefix).core"
    public static let webID = "\(prefix).web"

    public static func expectedProfileIDs(for config: StasisConfig) -> Set<String> {
        config.web.level == .open ? [coreID] : [coreID, webID]
    }

    public static func build(_ config: StasisConfig, emergencyCode: String? = nil, installedApps: [String] = []) -> BuildResult {
        var warnings: [String] = []
        let layout = homeScreenLayout(config, warnings: &warnings)

        // The home screen is the user's to arrange, so it isn't locked with a layout payload:
        // Stasis sends a starting arrangement instead (`Layout.iconLayoutJSON`).
        var core: [[String: Any]] = [restrictions(config)]
        if config.touches.quietBadges {
            let settings = quietApps(config, installedApps: installedApps).map {
                ["BundleIdentifier": $0, "NotificationsEnabled": true, "BadgesEnabled": false] as [String: Any]
            }
            core.append(payload("com.apple.notificationsettings", "Notifications", ["NotificationSettings": settings]))
        }
        if let footnote = config.touches.lockScreenFootnote, !footnote.isEmpty {
            core.append(payload("com.apple.shareddeviceconfiguration", "Lock Screen", ["LockScreenFootnote": footnote]))
        }

        var profiles = [profile(
            coreID, "Stasis · Core",
            "Keeps this iPhone simple: which apps are here, and quiet notifications. "
                + "Only the Mac that set up Stasis can change it.",
            core, removable: false)]

        var code: String?
        if let web = webPayloads(config.web) {
            var payloads = web
            let removable = config.web.emergencyAccess
            if removable {
                code = emergencyCode ?? EmergencyCode.generate()
                payloads.append(payload("com.apple.profileRemovalPassword", "Emergency Access", ["RemovalPassword": code!]))
            }
            profiles.append(profile(
                webID, "Stasis · Web",
                removable
                    ? "Limits the web. In an emergency, remove this profile with the code on your Stasis card."
                    : "Limits the web. Only the Mac that set up Stasis can change it.",
                payloads, removable: removable))
        }

        return BuildResult(
            profiles: profiles, emergencyCode: code,
            layout: layout.map { ($0.dock.map(describe), $0.pages.map { $0.map(describe) }) },
            homeScreen: layout.map { Layout(dock: $0.dock, pages: $0.pages) },
            warnings: warnings)
    }

    // MARK: Setup

    public static let setupID = "\(prefix).setup"

    public struct SetupApp: Sendable, Equatable {
        public let bundleID: String
        public let name: String
        public let storeID: Int
        public let icon: Data?

        public init(bundleID: String, name: String, storeID: Int, icon: Data?) {
            self.bundleID = bundleID
            self.name = name
            self.storeID = storeID
            self.icon = icon
        }
    }

    /// Temporary home screen icons, one per app to install, each opening that app's App Store page:
    /// one tap there and it's installed. Locking removes the profile with every other non-config one.
    public static func setupProfile(_ apps: [SetupApp]) -> Profile {
        let clips = apps.map { app in
            var keys: [String: Any] = [
                "URL": "https://apps.apple.com/app/id\(app.storeID)",
                "Label": "Get \(app.name)",
                "IsRemovable": true,
                "Precomposed": true,
            ]
            if let icon = app.icon { keys["Icon"] = icon }
            return payload("com.apple.webClip.managed", "Get \(app.bundleID)", keys)
        }
        return profile(
            setupID, "Stasis · Setup",
            "Shortcuts to the App Store for the apps you chose. Gone once the phone is locked.",
            clips, removable: true)
    }

    // MARK: Restrictions

    static func restrictions(_ config: StasisConfig) -> [String: Any] {
        var keys: [String: Any] = [
            "allowAppClips": false,
            "allowSpotlightInternetResults": false,
        ]
        switch config.mode {
        case .keep:
            keys["allowListedAppBundleIDs"] = allowlist(config)
            if !config.apps.contains(Catalog.appStore) { keys["allowAppInstallation"] = false }
        case .remove:
            keys["blockedAppBundleIDs"] = config.apps.uniqued()
            keys["allowAppInstallation"] = false
        }
        // Without the App Store the phone can't get a deleted app back, so deleting waits for the Mac.
        // Moving icons and "Remove from Home Screen" still work.
        if keys["allowAppInstallation"] as? Bool == false { keys["allowAppRemoval"] = false }
        return payload("com.apple.applicationaccess", "Apps", keys)
    }

    /// Kept apps plus Settings, and Safari so the Web profile alone decides whether it's visible.
    static func allowlist(_ config: StasisConfig) -> [String] {
        (config.apps + [Catalog.settings, Catalog.safari]).uniqued()
    }

    static func quietApps(_ config: StasisConfig, installedApps: [String] = []) -> [String] {
        let candidates: [String] = switch config.mode {
        case .keep: allowlist(config)
        case .remove: (Catalog.builtIns.map(\.bundleID) + installedApps).uniqued().filter { !config.apps.contains($0) }
        }
        return candidates.filter { !Catalog.loudApps.contains($0) }
    }

    // MARK: Home screen

    public enum Icon: Equatable, Sendable, Hashable {
        case app(String)
        case folder(String, [String])
    }

    public struct Layout: Equatable, Sendable {
        public let dock: [Icon]
        public let pages: [[Icon]]

        /// The file `cfgutil set-icon-layout` reads: the Dock, then each page.
        /// A folder is an array starting with its name. Empty pages stay (Dock only).
        public func iconLayoutJSON() throws -> Data {
            func entry(_ icon: Icon) -> Any {
                switch icon {
                case .app(let id): id
                case .folder(let name, let apps): [name] + apps
                }
            }
            return try JSONSerialization.data(withJSONObject: ([dock] + pages).map { $0.map(entry) })
        }
    }

    /// The home screen a config produces, exactly as the phone will show it. Nil in remove mode.
    public static func layout(for config: StasisConfig) -> Layout? {
        var warnings: [String] = []
        return homeScreenLayout(config, warnings: &warnings).map { Layout(dock: $0.dock, pages: $0.pages) }
    }

    /// Apps the phone will show (kept apps, Settings, and Safari unless the web is off).
    public static func visibleApps(for config: StasisConfig) -> [String] {
        var visible = allowlist(config)
        if config.web.level == .off { visible.removeAll { $0 == Catalog.safari } }
        return visible
    }

    /// iOS appends any allowed app missing from the layout, so every visible app gets placed here.
    static func homeScreenLayout(_ config: StasisConfig, warnings: inout [String]) -> (dock: [Icon], pages: [[Icon]])? {
        guard config.mode == .keep else {
            if config.homeScreen != nil {
                warnings.append("Home screen layout is ignored in remove mode: the full app list isn't known.")
            }
            return nil
        }
        let visible = visibleApps(for: config)
        let isVisible = Set(visible)

        let requested = config.homeScreen ?? HomeScreen(dock: Array(visible.prefix(4)))
        let validDock = requested.dock.filter(isVisible.contains).uniqued()
        let dock = Array(validDock.prefix(4))
        if validDock.count > 4 { warnings.append("The Dock holds 4 apps; extras were moved to the pages.") }

        var placed = Set(dock)
        var pages = requested.pages.map { page in
            page.filter { isVisible.contains($0) && placed.insert($0).inserted }
        }
        let rest = visible.filter { !placed.contains($0) }

        if requested.dockOnly {
            let folderApps = pages.flatMap { $0 } + rest
            let folder: [[Icon]] = folderApps.isEmpty ? [] : [[.folder("More", folderApps)]]
            return (dock.map(Icon.app), [[]] + folder)
        }
        if pages.isEmpty { pages = [[]] }
        pages[pages.count - 1] += rest
        // A full page spills onto the next one, as it does on the phone.
        let fitted = pages.flatMap { page in
            stride(from: 0, to: page.count, by: pageCapacity).map { Array(page[$0..<min($0 + pageCapacity, page.count)]) }
        }
        return (dock.map(Icon.app), fitted.map { $0.map(Icon.app) })
    }

    public enum Slot: Equatable, Sendable {
        case dock(Int)
        case page(Int, Int)
        case endOfPage(Int)
        case endOfDock
    }

    /// Moves an app on the home screen. Returns the updated HomeScreen written out in full so the phone matches the preview.
    public static func moving(_ app: String, to slot: Slot, in config: StasisConfig) -> HomeScreen? {
        guard let layout = layout(for: config) else { return nil }
        func apps(_ icons: [Icon]) -> [String] {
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
        return HomeScreen(dock: dock, pages: pages.filter { !$0.isEmpty }, dockOnly: config.homeScreen?.dockOnly ?? false)
    }

    /// Icons on one iPhone home screen page: 4 across, 6 down.
    public static let pageCapacity = 24

    static func describe(_ icon: Icon) -> String {
        switch icon {
        case .app(let id): Catalog.name(for: id)
        case .folder(let name, let apps): "\(name) [\(apps.map(Catalog.name(for:)).joined(separator: ", "))]"
        }
    }

    // MARK: Web

    static func webPayloads(_ web: Web) -> [[String: Any]]? {
        func filter(_ keys: [String: Any]) -> [String: Any] {
            payload("com.apple.webcontent-filter", "Web Filter", ["FilterType": "BuiltIn"].merging(keys) { $1 })
        }
        let bookmarks = web.sites.map {
            let normalized = url(for: $0)
            return ["URL": normalized, "Title": host(of: normalized)]
        }
        switch web.level {
        case .off:
            return [
                payload("com.apple.applicationaccess", "Safari", ["allowSafari": false]),
                filter(["AutoFilterEnabled": false, "AllowListBookmarks": bookmarks]),
            ]
        case .allowedSites:
            return [filter(["AutoFilterEnabled": false, "AllowListBookmarks": bookmarks])]
        case .filtered:
            return [filter(["AutoFilterEnabled": true, "DenyListURLs": web.blocked.map(url(for:))])]
        case .open:
            return nil
        }
    }

    static func host(of site: String) -> String {
        URL(string: site)?.host() ?? site
    }

    static func url(for site: String) -> String {
        site.contains("://") ? site : "https://\(site)"
    }

    // MARK: Plumbing

    /// Installed and removed at once to test the identity (see `Cfgutil.supervisesDevice`).
    static func checkProfile() -> Profile {
        profile(
            "\(prefix).check", "Stasis · Check", "Checks that this Mac supervises the phone. Removed right away.",
            [payload("com.apple.applicationaccess", "Check", ["allowAppClips": false])], removable: true)
    }

    static func payload(_ type: String, _ name: String, _ keys: [String: Any]) -> [String: Any] {
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "-")
        return [
            "PayloadType": type,
            "PayloadVersion": 1,
            "PayloadIdentifier": "\(prefix).\(slug).\(type)",
            "PayloadUUID": UUID().uuidString,
            "PayloadDisplayName": name,
        ].merging(keys) { $1 }
    }

    static func profile(_ id: String, _ name: String, _ description: String, _ payloads: [[String: Any]], removable: Bool) -> Profile {
        Profile(identifier: id, displayName: name, contents: [
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadIdentifier": id,
            "PayloadUUID": UUID().uuidString,
            "PayloadDisplayName": name,
            "PayloadDescription": description,
            "PayloadOrganization": "Stasis",
            "PayloadRemovalDisallowed": !removable,
            "PayloadContent": payloads,
        ])
    }
}

/// Emergency access codes: printed on paper, so no look-alike characters.
public enum EmergencyCode {
    static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    public static func generate() -> String {
        var rng = SystemRandomNumberGenerator()
        return (0..<4).map { _ in String((0..<4).map { _ in alphabet.randomElement(using: &rng)! }) }
            .joined(separator: "-")
    }
}

extension Sequence where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
