import AppIntents
import Foundation

/// An app to try opening, by URL scheme. Several schemes are guesses; finding out which work is the point.
struct Target: Identifiable, Hashable, Sendable {
    let name: String
    let url: URL
    var id: String { url.absoluteString }

    init(_ name: String, _ url: String) {
        self.name = name
        self.url = URL(string: url)!
    }

    static let apple: [Target] = [
        .init("Music", "music://"),
        .init("Maps", "maps://"),
        .init("Notes", "mobilenotes://"),
        .init("Calendar", "calshow://"),
        .init("Weather", "weather://"),
        .init("Photos", "photos-redirect://"),
        .init("Messages", "sms:"),
        .init("Phone (keypad)", "mobilephone://"),
        .init("Clock", "clock-alarm://"),
        .init("Settings", "App-prefs:"),
        .init("Wallet", "shoebox://"),
        .init("Find My", "findmy://"),
        .init("Files", "shareddocuments://"),
        .init("Podcasts", "podcasts://"),
        .init("Reminders", "x-apple-reminderkit://"),
        .init("Contacts", "contacts://"),
        .init("Passwords", "passwords://"),
        .init("Shortcuts", "shortcuts://"),
    ]

    static let thirdParty: [Target] = [
        .init("Todoist", "todoist://"),
        .init("Outlook", "ms-outlook://"),
        .init("Teams", "msteams://"),
        .init("1Password", "onepassword://"),
        .init("X", "twitter://"),
        .init("Claude", "claude://"),
        .init("HEY Email", "hey://"),
        .init("HEY Calendar", "heycalendar://"),
        .init("Authenticator", "msauth://"),
        .init("Grok", "grok://"),
    ]

    /// Round two: schemes the apps really declare (read from the iOS simulator), and better guesses.
    static let secondGuesses: [Target] = [
        .init("Contacts", "contact://"),
        .init("Phone (voicemail)", "vmshow://"),
        .init("Phone (favorites)", "mobilephone-favorites://"),
        .init("Phone (recents)", "mobilephone-recents://"),
        .init("Clock (world)", "clock-worldclock://"),
        .init("Clock (timer)", "clock-timer://"),
        .init("Clock (stopwatch)", "clock-stopwatch://"),
        .init("Passwords (via Settings)", "App-prefs:PASSWORDS"),
        .init("Calculator", "calc://"),
        .init("Voice Memos", "voicememos://"),
        .init("Health", "x-apple-health://"),
        .init("Stocks", "stocks://"),
        .init("FaceTime", "facetime://"),
        .init("Compass", "compass://"),
        .init("Camera", "camera://"),
        .init("HEY Calendar", "hey-calendar://"),
        .init("HEY Calendar", "heycal://"),
        .init("Grok", "grok-app://"),
    ]

    /// Apple's own apps open straight from a widget button; other apps' schemes need the bounce (see NOTES.md).
    var opensDirectly: Bool { Target.appleSchemes.contains(url.scheme?.lowercased() ?? "") }

    static let appleSchemes: Set<String> = Set((apple + secondGuesses).filter { !$0.name.contains("HEY") && !$0.name.contains("Grok") }
        .compactMap { $0.url.scheme?.lowercased() })

    /// Our own scheme: the app opens, then opens the target (the "bounce").
    var bounceURL: URL {
        var parts = URLComponents()
        parts.scheme = "lspike"
        parts.host = "open"
        parts.queryItems = [URLQueryItem(name: "u", value: url.absoluteString)]
        return parts.url!
    }
}

/// Method B: an interactive widget button whose intent hands the system a URL to open (iOS 18+).
struct OpenTargetIntent: AppIntent {
    static let title: LocalizedStringResource = "Open App"
    static let isDiscoverable = false

    @Parameter(title: "URL") var url: URL

    init() {}
    init(url: URL) { self.url = url }

    func perform() async throws -> some IntentResult & OpensIntent {
        SpikeLog.write("B intent ran", url.absoluteString)
        return .result(opensIntent: OpenURLIntent(url))
    }
}
