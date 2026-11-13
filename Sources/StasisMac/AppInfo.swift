import Foundation
import Observation
import StasisKit

/// Names and icons for any bundle ID, from the App Store lookup API, cached for the session.
@MainActor @Observable
final class AppInfoStore {
    struct Info: Hashable, Sendable {
        let bundleID: String
        let name: String
        let icon: URL?
        let seller: String?
        let storeID: Int?
    }

    private(set) var infos: [String: Info] = [:]
    private var requested: Set<String> = []
    private let country = Locale.current.region?.identifier.lowercased() ?? "us"

    func name(_ id: String) -> String {
        Catalog.isBuiltIn(id) || Catalog.companion(id) != nil ? Catalog.name(for: id) : infos[id]?.name ?? Catalog.name(for: id)
    }

    func icon(_ id: String) -> URL? { infos[id]?.icon ?? Catalog.companion(id)?.icon }

    /// Fetches anything not yet known, in one request.
    func load(_ ids: [String]) {
        let missing = ids.filter { !requested.contains($0) }
        guard !missing.isEmpty else { return }
        requested.formUnion(missing)
        let url = URL(string: "https://itunes.apple.com/lookup?country=\(country)&bundleId=\(missing.joined(separator: ","))")!
        Task {
            for info in await Self.fetch(url) { infos[info.bundleID] = info }
        }
    }

    /// What the setup profile needs per app: App Store ID, label, and the real icon as PNG.
    func setupApps(for ids: [String]) async -> [ProfileBuilder.SetupApp] {
        let missing = ids.filter { infos[$0]?.storeID == nil }
        if !missing.isEmpty {
            let url = URL(string: "https://itunes.apple.com/lookup?country=\(country)&bundleId=\(missing.joined(separator: ","))")!
            for info in await Self.fetch(url) { infos[info.bundleID] = info }
        }
        var apps: [ProfileBuilder.SetupApp] = []
        for id in ids {
            guard let info = infos[id], let storeID = info.storeID else { continue }
            var icon: Data?
            if let png = info.icon.flatMap({ URL(string: $0.absoluteString.replacingOccurrences(of: ".jpg", with: ".png")) }) {
                icon = try? await URLSession.shared.data(from: png).0
            }
            apps.append(.init(bundleID: id, name: info.name, storeID: storeID, icon: icon))
        }
        return apps
    }

    func search(_ term: String) async -> [Info] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            .init(name: "term", value: term), .init(name: "entity", value: "software"),
            .init(name: "country", value: country), .init(name: "limit", value: "15"),
        ]
        let results = await Self.fetch(components.url!)
        for info in results { infos[info.bundleID] = info }
        return results
    }

    private nonisolated static func fetch(_ url: URL) async -> [Info] {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = object["results"] as? [[String: Any]]
        else { return [] }
        return results.compactMap { r in
            guard let id = r["bundleId"] as? String, let name = r["trackName"] as? String else { return nil }
            let art = (r["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "256x256bb")
            return Info(
                bundleID: id, name: shortName(name), icon: art.flatMap(URL.init(string:)),
                seller: r["sellerName"] as? String, storeID: r["trackId"] as? Int)
        }
    }

    /// "Gmail - Email by Google" → "Gmail", like the home screen label.
    nonisolated static func shortName(_ name: String) -> String {
        let cut = name.components(separatedBy: CharacterSet(charactersIn: "-–—:")).first ?? name
        return cut.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "Apple ", with: "")
    }
}

