import AppKit
import Foundation
import Observation
import StasisKit

/// Checks GitHub Releases for a newer Stasis version (rate-limited to once a day in the background).
@MainActor @Observable
final class UpdateChecker {
    struct Release: Equatable, Sendable {
        let version: String
        let url: URL
        let notes: String?
    }

    enum Result: Equatable {
        case available(Release)
        case upToDate(String)
        case failed(String)
    }

    static let repo = "skuthus/Stasis"
    private static let lastCheckKey = "lastUpdateCheck"

    var checking = false
    var result: Result?

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.2"
    }

    func checkInBackgroundIfDue() async {
        let last = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        guard Date().timeIntervalSince1970 - last > 24 * 3600 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
        guard let release = await fetchLatest(), isNewer(release.version) else { return }
        result = .available(release)
    }

    func checkManually() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
        guard let release = await fetchLatest() else {
            result = .failed("Couldn’t reach GitHub Releases to check for updates.")
            return
        }
        result = isNewer(release.version) ? .available(release) : .upToDate(currentVersion)
    }

    private func isNewer(_ tag: String) -> Bool {
        guard let latest = AppVersion(tag), let current = AppVersion(currentVersion) else { return false }
        return latest > current
    }

    private func fetchLatest() async -> Release? {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("StasisMac/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let html = json["html_url"] as? String,
              let releaseURL = URL(string: html)
        else { return nil }
        let notes = (json["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Release(version: tag, url: releaseURL, notes: notes?.isEmpty == true ? nil : notes)
    }
}
