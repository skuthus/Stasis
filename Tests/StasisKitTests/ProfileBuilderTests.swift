import Foundation
import Testing
@testable import StasisKit

let phone = Catalog.phone, messages = Catalog.messages, settings = Catalog.settings, safari = Catalog.safari
let clock = "com.apple.mobiletimer", maps = "com.apple.Maps", notes = "com.apple.mobilenotes"

func payloads(_ profile: Profile) -> [[String: Any]] {
    profile.contents["PayloadContent"] as! [[String: Any]]
}

func payload(_ profile: Profile, _ type: String) -> [String: Any]? {
    payloads(profile).first { $0["PayloadType"] as? String == type }
}

func ids(_ items: Any?) -> [String] {
    (items as! [[String: Any]]).map { $0["BundleID"] as? String ?? "Folder:\($0["DisplayName"]!)" }
}

@Suite struct Core {
    @Test func keepModeAllowlistsKeptAppsPlusSettingsAndSafari() {
        let result = ProfileBuilder.build(StasisConfig(name: "t", mode: .keep, apps: [phone, messages]))
        let apps = payload(result.profiles[0], "com.apple.applicationaccess")!
        #expect(apps["allowListedAppBundleIDs"] as? [String] == [phone, messages, settings, safari])
        #expect(apps["allowAppInstallation"] as? Bool == false)
        #expect(apps["allowAppClips"] as? Bool == false)
        #expect(result.profiles[0].contents["PayloadRemovalDisallowed"] as? Bool == true)
    }

    @Test func keepingAppStoreLeavesInstallsOn() {
        let result = ProfileBuilder.build(StasisConfig(name: "t", mode: .keep, apps: [phone, Catalog.appStore]))
        let apps = payload(result.profiles[0], "com.apple.applicationaccess")!
        #expect(apps["allowAppInstallation"] == nil)
        #expect(apps["allowAppRemoval"] == nil)
    }

    @Test func deletingAppsOffWhileAppStoreIsLocked() {
        for config in [
            StasisConfig(name: "t", mode: .keep, apps: [phone]),
            StasisConfig(name: "t", mode: .remove, apps: ["com.burbn.instagram"]),
        ] {
            #expect(payload(ProfileBuilder.build(config).profiles[0], "com.apple.applicationaccess")!["allowAppRemoval"] as? Bool == false)
        }
    }

    @Test func removeModeBlocksAppsAndLocksAppStore() {
        let result = ProfileBuilder.build(StasisConfig(name: "t", mode: .remove, apps: ["com.burbn.instagram"]))
        let apps = payload(result.profiles[0], "com.apple.applicationaccess")!
        #expect(apps["blockedAppBundleIDs"] as? [String] == ["com.burbn.instagram"])
        #expect(apps["allowListedAppBundleIDs"] == nil)
        #expect(apps["allowAppInstallation"] as? Bool == false)
        #expect(payload(result.profiles[0], "com.apple.homescreenlayout") == nil)
    }

    @Test func quietBadgesSparePhoneAndMessages() {
        let result = ProfileBuilder.build(StasisConfig(name: "t", mode: .keep, apps: [phone, messages, clock]))
        let settingsList = payload(result.profiles[0], "com.apple.notificationsettings")!["NotificationSettings"] as! [[String: Any]]
        let quiet = settingsList.map { $0["BundleIdentifier"] as! String }
        #expect(quiet == [clock, settings, safari])
        #expect(settingsList.allSatisfy { $0["BadgesEnabled"] as? Bool == false })
    }

    @Test func footnoteOnlyWhenSet() {
        let without = ProfileBuilder.build(StasisConfig(name: "t", mode: .keep, apps: [phone]))
        #expect(payload(without.profiles[0], "com.apple.shareddeviceconfiguration") == nil)
        let with = ProfileBuilder.build(StasisConfig(
            name: "t", mode: .keep, apps: [phone], touches: Touches(lockScreenFootnote: "present")))
        #expect(payload(with.profiles[0], "com.apple.shareddeviceconfiguration")?["LockScreenFootnote"] as? String == "present")
    }
}

@Suite struct HomeScreenLayout {
    /// The `set-icon-layout` file: Dock, then pages; a folder is [name, apps...].
    func layout(_ config: StasisConfig) -> [[Any]] {
        let data = try! ProfileBuilder.build(config).homeScreen!.iconLayoutJSON()
        return try! JSONSerialization.jsonObject(with: data) as! [[Any]]
    }

    @Test func coreNeverLocksTheHomeScreen() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages], homeScreen: HomeScreen(dock: [phone, messages]))
        #expect(payload(ProfileBuilder.build(config).profiles[0], "com.apple.homescreenlayout") == nil)
    }

    @Test func everyVisibleAppIsPlaced() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages, clock, maps, notes],
            homeScreen: HomeScreen(dock: [phone, messages], pages: [[maps]]), web: Web(level: .open))
        let l = layout(config)
        #expect(l[0] as? [String] == [phone, messages])
        #expect(l.dropFirst().map { $0 as? [String] } == [[maps, clock, notes, settings, safari]])
    }

    @Test func safariLeftOffWhenWebIsOff() {
        let l = layout(StasisConfig(name: "t", mode: .keep, apps: [phone, clock], web: Web(level: .off)))
        let everything = l.flatMap { $0 as! [String] }
        #expect(!everything.contains(safari))
        #expect(everything.contains(settings))
    }

    @Test func dockOnlyLeavesPageOneEmptyWithFolder() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages, clock],
            homeScreen: HomeScreen(dock: [phone, messages], dockOnly: true))
        let l = layout(config)
        #expect(l.count == 3)
        #expect(l[1].isEmpty)
        #expect(l[2].first as? [String] == ["More", clock, settings])
    }

    @Test func dockCapsAtFourAndIgnoresUnkeptApps() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages, clock, maps, notes],
            homeScreen: HomeScreen(dock: [phone, "com.apple.news", messages, clock, maps, notes]))
        #expect(layout(config)[0] as? [String] == [phone, messages, clock, maps])
        #expect(!ProfileBuilder.build(config).warnings.isEmpty)
    }

    @Test func fullPagesSpillOntoTheNext() {
        let many = (1...30).map { "com.example.app\($0)" }
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages] + many,
            homeScreen: HomeScreen(dock: [phone, messages], pages: [many]), web: Web(level: .off))
        let pages = layout(config).dropFirst()
        #expect(pages.map(\.count) == [24, 7])  // 30 apps, then Settings
        #expect(pages.first?.first as? String == "com.example.app1")
    }

    @Test func removeModeLeavesTheArrangementAlone() {
        #expect(ProfileBuilder.build(StasisConfig(name: "t", mode: .remove, apps: [clock])).homeScreen == nil)
    }
}

@Suite struct WebProfile {
    func web(_ level: Web.Level, emergency: Bool = true) -> BuildResult {
        ProfileBuilder.build(StasisConfig(
            name: "t", mode: .keep, apps: [phone],
            web: Web(level: level, sites: ["https://en.wikipedia.org/"], blocked: ["x.com"], emergencyAccess: emergency)))
    }

    @Test func offTurnsSafariOffAndAllowlistsSites() {
        let result = web(.off)
        let profile = result.profiles[1]
        #expect(payload(profile, "com.apple.applicationaccess")?["allowSafari"] as? Bool == false)
        let filter = payload(profile, "com.apple.webcontent-filter")!
        #expect((filter["AllowListBookmarks"] as! [[String: String]]) == [["URL": "https://en.wikipedia.org/", "Title": "en.wikipedia.org"]])
    }

    @Test func emergencyAccessAddsRemovalCode() {
        let result = web(.allowedSites)
        let code = result.emergencyCode!
        #expect(payload(result.profiles[1], "com.apple.profileRemovalPassword")?["RemovalPassword"] as? String == code)
        #expect(result.profiles[1].contents["PayloadRemovalDisallowed"] as? Bool == false)
        #expect(code.count == 19)
        #expect(code.allSatisfy { $0 == "-" || EmergencyCode.alphabet.contains($0) })
    }

    @Test func noEmergencyAccessMeansNotRemovable() {
        let result = web(.allowedSites, emergency: false)
        #expect(result.emergencyCode == nil)
        #expect(payload(result.profiles[1], "com.apple.profileRemovalPassword") == nil)
        #expect(result.profiles[1].contents["PayloadRemovalDisallowed"] as? Bool == true)
    }

    @Test func filteredBlocksSitesAndAdultContent() {
        let filter = payload(web(.filtered).profiles[1], "com.apple.webcontent-filter")!
        #expect(filter["DenyListURLs"] as? [String] == ["https://x.com"])
        #expect(filter["AutoFilterEnabled"] as? Bool == true)
    }

    @Test func openHasNoWebProfile() {
        let result = web(.open)
        #expect(result.profiles.map(\.identifier) == [ProfileBuilder.coreID])
        #expect(result.emergencyCode == nil)
    }
}

@Suite struct Shipped {
    @Test func bundlesLoadAndBuild() throws {
        let all = try Bundles.all()
        #expect(all.map(\.id) == ["most-minimal", "essentials", "productivity", "no-social-media"])
        for entry in all {
            for profile in ProfileBuilder.build(entry.config).profiles {
                let data = try profile.data()
                #expect(try PropertyListSerialization.propertyList(from: data, format: nil) is [String: Any])
            }
        }
    }

    @Test func configRoundTrips() throws {
        let config = try #require(try Bundles.named("essentials"))
        #expect(try JSONDecoder().decode(StasisConfig.self, from: config.encoded()) == config)
    }
}

@Suite struct SetupShortcuts {
    @Test func oneAppStoreIconPerApp() {
        let profile = ProfileBuilder.setupProfile([
            .init(bundleID: "org.wikimedia.wikipedia", name: "Wikipedia", storeID: 324715238, icon: Data([1, 2, 3])),
            .init(bundleID: "com.google.Gmail", name: "Gmail", storeID: 422689480, icon: nil),
        ])
        #expect(profile.identifier == ProfileBuilder.setupID)
        #expect(profile.contents["PayloadRemovalDisallowed"] as? Bool == false)
        let clips = payloads(profile)
        #expect(clips.allSatisfy { $0["PayloadType"] as? String == "com.apple.webClip.managed" })
        #expect(clips.map { $0["Label"] as? String } == ["Get Wikipedia", "Get Gmail"])
        #expect(clips[0]["URL"] as? String == "https://apps.apple.com/app/id324715238")
        #expect(clips[0]["Icon"] as? Data == Data([1, 2, 3]))
        #expect(clips[1]["Icon"] == nil)
        #expect(Set(clips.map { $0["PayloadIdentifier"] as! String }).count == 2)
    }

    @Test func applyTreatsSetupAsStale() {
        // Applier removes every app.stasis.* profile not in the build, so locking clears the shortcuts.
        let wanted = Set(ProfileBuilder.build(StasisConfig(name: "t", mode: .keep, apps: [phone])).profiles.map(\.identifier))
        #expect(!wanted.contains(ProfileBuilder.setupID))
        #expect(ProfileBuilder.setupID.hasPrefix(ProfileBuilder.prefix + "."))
    }
}

@Suite struct InstallWindow {
    @Test func webOffOpensSafariToAppStorePagesOnly() {
        let config = StasisConfig(name: "t", mode: .keep, apps: [phone], web: Web(level: .off)).openedForInstalls()
        #expect(config.apps.contains(Catalog.appStore))
        #expect(config.web.level == .allowedSites)
        #expect(config.web.sites == ["https://apps.apple.com/"])
        let core = ProfileBuilder.build(config).profiles[0]
        #expect(payload(core, "com.apple.applicationaccess")!["allowAppInstallation"] == nil)
    }

    @Test func allowedSitesKeepTheirSites() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone], web: Web(level: .allowedSites, sites: ["https://bank.example/"])
        ).openedForInstalls()
        #expect(config.web.sites == ["https://bank.example/", "https://apps.apple.com/"])
    }

    @Test func filteredAndOpenStayPut() {
        let filtered = StasisConfig(name: "t", mode: .keep, apps: [phone], web: Web(level: .filtered, blocked: ["x.com", "apps.apple.com"]))
        #expect(filtered.openedForInstalls().web.blocked == ["x.com"])
        let open = StasisConfig(name: "t", mode: .keep, apps: [phone], web: Web(level: .open))
        #expect(open.openedForInstalls().web == open.web)
    }
}

@Suite struct BuiltInApps {
    /// Preinstalled apps that are also on the App Store must never become Get icons.
    @Test func preinstalledAppsOnTheAppStoreAreBuiltIn() {
        for id in ["com.apple.Passwords", "com.apple.games", "com.apple.Preview", "com.apple.journal"] {
            #expect(Catalog.isBuiltIn(id), "\(id)")
        }
        #expect(!Catalog.isBuiltIn("com.apple.Keynote"))
    }

    @Test func noDuplicates() {
        #expect(Set(Catalog.builtIns.map(\.bundleID)).count == Catalog.builtIns.count)
    }
}

@Suite struct StasisApps {
    /// An unreleased Stasis app can be kept but must never become a Get icon or an install to wait for.
    @Test func unreleasedCompanionIsNotADownload() throws {
        let launcher = try #require(Catalog.companion("com.skylerschoos.stasis.launcher"))
        #expect(launcher.storeID == nil)
        #expect(!Catalog.isDownload(launcher.bundleID))
        #expect(Catalog.name(for: launcher.bundleID) == "Stasis Launcher")
        #expect(Catalog.isDownload("com.todoist.ios"))
        #expect(!Catalog.isDownload(Catalog.messages))
    }

    @Test func companionIconsShip() {
        for app in Catalog.companions { #expect(app.icon != nil, "\(app.bundleID)") }
    }
}
