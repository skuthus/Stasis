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

    private func lookupURL(for ids: [String]) -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [
            .init(name: "country", value: country),
            .init(name: "bundleId", value: ids.joined(separator: ",")),
        ]
        return components?.url
    }

    /// Fetches anything not yet known, in one request. Failed requests aren't pinned, so going online recovers.
    func load(_ ids: [String]) {
        let missing = ids.filter { !requested.contains($0) }
        guard !missing.isEmpty, let url = lookupURL(for: missing) else { return }
        requested.formUnion(missing)
        Task {
            guard let results = await Self.fetch(url) else {
                requested.subtract(missing)
                return
            }
            for info in results { infos[info.bundleID] = info }
        }
    }

    /// What the setup profile needs per app: App Store ID, label, and the real icon as PNG.
    func setupApps(for ids: [String]) async -> [ProfileBuilder.SetupApp] {
        let missing = ids.filter { infos[$0]?.storeID == nil }
        if !missing.isEmpty, let url = lookupURL(for: missing), let results = await Self.fetch(url) {
            for info in results { infos[info.bundleID] = info }
        }
        let targets = ids.compactMap { id -> (String, Info, Int)? in
            guard let info = infos[id], let storeID = info.storeID else { return nil }
            return (id, info, storeID)
        }
        let iconDataByID: [String: Data] = await withTaskGroup(of: (String, Data?).self) { group in
            for (id, info, _) in targets {
                group.addTask { (id, await Self.downloadIcon(from: info.icon)) }
            }
            var result: [String: Data] = [:]
            for await (id, data) in group {
                if let data { result[id] = data }
            }
            return result
        }
        return targets.map { id, info, storeID in
            .init(bundleID: id, name: info.name, storeID: storeID, icon: iconDataByID[id])
        }
    }

    func search(_ term: String) async -> [Info] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            .init(name: "term", value: term), .init(name: "entity", value: "software"),
            .init(name: "country", value: country), .init(name: "limit", value: "15"),
        ]
        guard let url = components.url, let results = await Self.fetch(url) else { return [] }
        for info in results { infos[info.bundleID] = info }
        return results
    }

    private nonisolated static func downloadIcon(from iconURL: URL?) async -> Data? {
        guard let iconURL else { return nil }
        let pngURL = URL(string: iconURL.absoluteString.replacingOccurrences(of: ".jpg", with: ".png"))
        for candidate in [pngURL, iconURL].compactMap({ $0 }) {
            guard let (data, response) = try? await URLSession.shared.data(from: candidate),
                  (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty
            else { continue }
            return data
        }
        return nil
    }

    private nonisolated static func fetch(_ url: URL) async -> [Info]? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = object["results"] as? [[String: Any]]
        else { return nil }
        return results.compactMap { r in
            guard let id = r["bundleId"] as? String, let name = r["trackName"] as? String else { return nil }
            let art = (r["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "256x256bb")
            return Info(
                bundleID: id, name: Catalog.shortName(name), icon: art.flatMap(URL.init(string:)),
                seller: r["sellerName"] as? String, storeID: r["trackId"] as? Int)
        }
    }
}

