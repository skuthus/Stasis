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
        #expect(payload(result.profiles[0], "com.apple.applicationaccess")!["allowAppInstallation"] == nil)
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
    func layout(_ config: StasisConfig) -> [String: Any] {
        payload(ProfileBuilder.build(config).profiles[0], "com.apple.homescreenlayout")!
    }

    @Test func everyVisibleAppIsPlaced() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages, clock, maps, notes],
            homeScreen: HomeScreen(dock: [phone, messages], pages: [[maps]]), web: Web(level: .open))
        let l = layout(config)
        #expect(ids(l["Dock"]) == [phone, messages])
        #expect((l["Pages"] as! [Any]).map(ids) == [[maps, clock, notes, settings, safari]])
    }

    @Test func safariLeftOffWhenWebIsOff() {
        let l = layout(StasisConfig(name: "t", mode: .keep, apps: [phone, clock], web: Web(level: .off)))
        let everything = ids(l["Dock"]) + (l["Pages"] as! [Any]).flatMap(ids)
        #expect(!everything.contains(safari))
        #expect(everything.contains(settings))
    }

    @Test func dockOnlyLeavesPageOneEmptyWithFolder() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages, clock],
            homeScreen: HomeScreen(dock: [phone, messages], dockOnly: true))
        let pages = layout(config)["Pages"] as! [[[String: Any]]]
        #expect(pages.count == 2)
        #expect(pages[0].isEmpty)
        #expect(pages[1][0]["Type"] as? String == "Folder")
        let folderApps = (pages[1][0]["Pages"] as! [[[String: Any]]])[0].map { $0["BundleID"] as! String }
        #expect(folderApps == [clock, settings])
    }

    @Test func dockCapsAtFourAndIgnoresUnkeptApps() {
        let config = StasisConfig(
            name: "t", mode: .keep, apps: [phone, messages, clock, maps, notes],
            homeScreen: HomeScreen(dock: [phone, "com.apple.news", messages, clock, maps, notes]))
        let result = ProfileBuilder.build(config)
        #expect(ids(payload(result.profiles[0], "com.apple.homescreenlayout")!["Dock"]) == [phone, messages, clock, maps])
        #expect(!result.warnings.isEmpty)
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
