import ArgumentParser
import Foundation
import StasisKit

@main
struct Stasis: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Turn a spare iPhone into a dumb phone that stays that way.",
        subcommands: [Bundles.self, Init.self, Build.self, Apply.self, Status.self, Release.self])
}

// MARK: - Bundles

extension Stasis {
    struct Bundles: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List the starter bundles.")

        func run() throws {
            for entry in try StasisKit.Bundles.all() {
                let c = entry.config
                let apps = c.apps.map(Catalog.name(for:)).joined(separator: ", ")
                print("\(entry.id)  \(c.name) · \(c.mode == .keep ? "keeps" : "removes") \(apps) · web \(c.web.level.rawValue)")
            }
        }
    }

    struct Init: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Start a config from a bundle.")

        @Option(name: .shortAndLong, help: "Bundle to start from (see `stasis bundles`).")
        var bundle = "essentials"

        @Argument(help: "Where to write the config.")
        var output = "my.stasis"

        func run() throws {
            guard let config = try StasisKit.Bundles.named(bundle) else {
                throw ValidationError("No bundle named \(bundle). Run `stasis bundles`.")
            }
            let url = URL(filePath: output)
            guard !FileManager.default.fileExists(atPath: url.path) else {
                throw ValidationError("\(output) already exists.")
            }
            try config.encoded().write(to: url)
            print("Wrote \(output) from \(config.name). Edit it, then `stasis apply \(output)`.")
        }
    }
}

// MARK: - Build and apply

struct ConfigOptions: ParsableArguments {
    @Argument(help: "A .stasis config file.")
    var config: String

    func load() throws -> StasisConfig {
        try StasisConfig.load(from: URL(filePath: config))
    }
}

extension Stasis {
    struct Build: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Write the profiles for a config without touching the phone.")

        @OptionGroup var options: ConfigOptions

        @Option(name: .shortAndLong, help: "Output folder.")
        var output = "profiles"

        func run() throws {
            let result = ProfileBuilder.build(try options.load())
            let folder = URL(filePath: output, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for profile in result.profiles {
                try profile.data().write(to: folder.appending(path: profile.filename))
                print("Wrote \(output)/\(profile.filename)")
            }
            summarize(result)
        }
    }

    struct Apply: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Lock the connected iPhone to a config.")

        @OptionGroup var options: ConfigOptions

        func run() throws {
            let config = try options.load()
            let identity = Identity.standard
            guard identity.exists else {
                throw ValidationError("No supervision identity in \(Identity.directory.path).")
            }
            let cfgutil = Cfgutil(identity: identity)
            let device = try cfgutil.device()
            guard device.isSupervised else {
                throw ValidationError("\(device.name) isn't supervised. Stasis needs a supervised iPhone.")
            }

            let result = ProfileBuilder.build(config)
            let folder = FileManager.default.temporaryDirectory.appending(path: "stasis-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let urls = try result.profiles.map { profile in
                let url = folder.appending(path: profile.filename)
                try profile.data().write(to: url)
                return url
            }

            let wanted = Set(result.profiles.map(\.identifier))
            let stale = device.profiles.map(\.identifier).filter {
                $0.hasPrefix(ProfileBuilder.prefix + ".") && !wanted.contains($0)
            }
            try cfgutil.remove(stale)
            try cfgutil.install(urls)

            print("Applied \(config.name) to \(device.name) (iOS \(device.osVersion)).")
            for profile in result.profiles { print("  installed \(profile.displayName)") }
            for id in stale { print("  removed \(id)") }
            summarize(result)
            if let code = result.emergencyCode {
                let file = Identity.directory.appending(path: "emergency-code.txt")
                try (code + "\n").write(to: file, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
                print("\nEmergency code: \(code)")
                print("Write it on your Stasis card. Removing Stasis · Web with it reopens the web.")
                print("Applying again makes a new code. Also saved to \(file.path).")
            }
        }
    }
}

func summarize(_ result: BuildResult) {
    if let layout = result.layout {
        print("\nHome screen")
        print("  Dock: \(layout.dock.joined(separator: ", "))")
        for (i, page) in layout.pages.enumerated() {
            print("  Page \(i + 1): \(page.isEmpty ? "(empty)" : page.joined(separator: ", "))")
        }
    }
    for warning in result.warnings { print("Note: \(warning)") }
}

// MARK: - Status and release

extension Stasis {
    struct Status: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Show the connected iPhone and its Stasis profiles.")

        func run() throws {
            let device = try Cfgutil().device()
            let supervision = device.isSupervised ? "supervised by \(device.organization ?? "unknown")" : "not supervised"
            print("\(device.name) · iOS \(device.osVersion) · \(supervision)")
            let ours = device.profiles.filter { $0.identifier.hasPrefix(ProfileBuilder.prefix + ".") }
            if ours.isEmpty { print("No Stasis profiles installed.") }
            for profile in ours { print("  \(profile.name) (\(profile.identifier))") }
        }
    }

    struct Release: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Remove every Stasis profile, restoring the full phone.")

        func run() throws {
            let cfgutil = Cfgutil(identity: Identity.standard)
            let ids = try cfgutil.device().profiles.map(\.identifier).filter { $0.hasPrefix(ProfileBuilder.prefix + ".") }
            try cfgutil.remove(ids)
            print(ids.isEmpty ? "Nothing to remove." : "Removed \(ids.count) Stasis profile(s). The phone is back to normal.")
        }
    }
}
