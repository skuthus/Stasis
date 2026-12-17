import Foundation

/// Built-in iOS apps Stasis knows about, by bundle ID.
public enum Catalog {
    public struct App: Sendable, Hashable {
        public let bundleID: String
        public let name: String
    }

    public static let phone = "com.apple.mobilephone"
    public static let messages = "com.apple.MobileSMS"
    public static let facetime = "com.apple.facetime"
    public static let settings = "com.apple.Preferences"
    public static let safari = "com.apple.mobilesafari"
    public static let appStore = "com.apple.AppStore"

    /// Apps that keep their badges when quiet badges are on.
    public static let loudApps: Set<String> = [phone, messages, facetime]

    /// Everything a freshly erased iPhone ships with (iOS 27). Many are also on the App Store, since they
    /// can be deleted, but they never need downloading, and the phone doesn't list them as installed apps.
    public static let builtIns: [App] = [
        App(bundleID: phone, name: "Phone"),
        App(bundleID: messages, name: "Messages"),
        App(bundleID: facetime, name: "FaceTime"),
        App(bundleID: "com.apple.mobiletimer", name: "Clock"),
        App(bundleID: "com.apple.camera", name: "Camera"),
        App(bundleID: "com.apple.mobileslideshow", name: "Photos"),
        App(bundleID: "com.apple.Maps", name: "Maps"),
        App(bundleID: "com.apple.mobilecal", name: "Calendar"),
        App(bundleID: "com.apple.mobilenotes", name: "Notes"),
        App(bundleID: "com.apple.reminders", name: "Reminders"),
        App(bundleID: "com.apple.weather", name: "Weather"),
        App(bundleID: "com.apple.calculator", name: "Calculator"),
        App(bundleID: "com.apple.Music", name: "Music"),
        App(bundleID: "com.apple.podcasts", name: "Podcasts"),
        App(bundleID: "com.apple.Passbook", name: "Wallet"),
        App(bundleID: "com.apple.Passwords", name: "Passwords"),
        App(bundleID: "com.apple.findmy", name: "Find My"),
        App(bundleID: "com.apple.mobilemail", name: "Mail"),
        App(bundleID: "com.apple.DocumentsApp", name: "Files"),
        App(bundleID: "com.apple.Preview", name: "Preview"),
        App(bundleID: "com.apple.MobileAddressBook", name: "Contacts"),
        App(bundleID: "com.apple.VoiceMemos", name: "Voice Memos"),
        App(bundleID: "com.apple.Translate", name: "Translate"),
        App(bundleID: "com.apple.compass", name: "Compass"),
        App(bundleID: "com.apple.Health", name: "Health"),
        App(bundleID: "com.apple.Fitness", name: "Fitness"),
        App(bundleID: "com.apple.Bridge", name: "Watch"),
        App(bundleID: "com.apple.Home", name: "Home"),
        App(bundleID: "com.apple.journal", name: "Journal"),
        App(bundleID: "com.apple.iBooks", name: "Books"),
        App(bundleID: "com.apple.news", name: "News"),
        App(bundleID: "com.apple.stocks", name: "Stocks"),
        App(bundleID: "com.apple.tips", name: "Tips"),
        App(bundleID: "com.apple.tv", name: "TV"),
        App(bundleID: "com.apple.games", name: "Games"),
        App(bundleID: "com.apple.MobileStore", name: "iTunes Store"),
        App(bundleID: "com.apple.freeform", name: "Freeform"),
        App(bundleID: "com.apple.GenerativePlaygroundApp", name: "Image Playground"),
        App(bundleID: "com.apple.Magnifier", name: "Magnifier"),
        App(bundleID: "com.apple.measure", name: "Measure"),
        App(bundleID: "com.apple.shortcuts", name: "Shortcuts"),
        App(bundleID: safari, name: "Safari"),
        App(bundleID: appStore, name: "App Store"),
        App(bundleID: settings, name: "Settings"),
    ]

    /// Third-party apps the shipped bundles mention (verified with the iTunes lookup API).
    public static let knownApps: [App] = [
        App(bundleID: "com.burbn.instagram", name: "Instagram"),
        App(bundleID: "com.atebits.Tweetie2", name: "X"),
        App(bundleID: "com.facebook.Facebook", name: "Facebook"),
        App(bundleID: "com.facebook.Messenger", name: "Messenger"),
        App(bundleID: "com.zhiliaoapp.musically", name: "TikTok"),
        App(bundleID: "com.toyopagroup.picaboo", name: "Snapchat"),
        App(bundleID: "com.reddit.Reddit", name: "Reddit"),
        App(bundleID: "com.burbn.barcelona", name: "Threads"),
        App(bundleID: "pinterest", name: "Pinterest"),
        App(bundleID: "com.linkedin.LinkedIn", name: "LinkedIn"),
        App(bundleID: "com.google.ios.youtube", name: "YouTube"),
        App(bundleID: "xyz.blueskyweb.app", name: "Bluesky"),
    ]

    /// Stasis's own iPhone apps, offered in the picker alongside Apple's. One without an App Store ID
    /// isn't released yet: it can be kept, but there's nothing to download, so it gets no Get icon.
    public struct Companion: Sendable, Hashable {
        public let bundleID: String
        public let name: String
        public let summary: String
        public let storeID: Int?

        /// Bundled with Stasis, since the App Store lookup can't find an unreleased app.
        public var icon: URL? {
            Bundles.resources.url(forResource: bundleID, withExtension: "png", subdirectory: "Companions")
        }
    }

    public static let companions: [Companion] = [
        Companion(bundleID: "com.skylerschoos.stasis.launcher", name: "Stasis Launcher",
                  summary: "A Home Screen widget that lists your apps by name.", storeID: nil),
    ]

    /// Companions shown in the picker: all in debug builds, only App Store–released ones in release builds.
    public static var availableCompanions: [Companion] {
        #if DEBUG
        companions
        #else
        companions.filter { $0.storeID != nil }
        #endif
    }

    private static let companionsByID = Dictionary(uniqueKeysWithValues: companions.map { ($0.bundleID, $0) })

    public static func companion(_ bundleID: String) -> Companion? { companionsByID[bundleID] }

    /// Kept apps the phone gets from the App Store: not built in, and not an unreleased companion.
    public static func isDownload(_ bundleID: String) -> Bool {
        !isBuiltIn(bundleID) && (companion(bundleID).map { $0.storeID != nil } ?? true)
    }

    private static let builtInIDs = Set(builtIns.map(\.bundleID))

    public static func isBuiltIn(_ bundleID: String) -> Bool { builtInIDs.contains(bundleID) }

    private static let names = Dictionary(uniqueKeysWithValues:
        (builtIns + knownApps).map { ($0.bundleID, $0.name) } + companions.map { ($0.bundleID, $0.name) })

    public static func name(for bundleID: String) -> String {
        names[bundleID] ?? bundleID
    }

    /// "Gmail - Email by Google" → "Gmail", preserving hyphenated brand names like "T-Mobile" and "Wi-Fi".
    public static func shortName(_ name: String) -> String {
        let separators = [" - ", " – ", " — ", "—", ": ", " : "]
        let cutIndex = separators.compactMap { name.range(of: $0)?.lowerBound }.min()
        var short = (cutIndex.map { String(name[..<$0]) } ?? name).trimmingCharacters(in: .whitespaces)
        if short.hasPrefix("Apple ") { short.removeFirst("Apple ".count) }
        return short
    }
}
