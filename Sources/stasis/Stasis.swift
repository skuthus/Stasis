import ArgumentParser
import Foundation
import StasisKit

@main
struct Stasis: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Turn a spare iPhone into a dumb phone that stays that way.",
        subcommands: [Bundles.self, Init.self, Build.self, Apply.self, Status.self, Release.self, CreateIdentity.self])
}

extension Stasis {
    struct CreateIdentity: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "identity", abstract: "Create the supervision identity (never replaces an existing one).")

        @Option(help: "Folder for the identity files.")
        var directory = Identity.directory.path

        func run() throws {
            let folder = URL(filePath: directory, directoryHint: .isDirectory)
            let identity = Identity(
                certificate: folder.appending(path: "stasis.cert.der"),
                privateKey: folder.appending(path: "stasis.key.der"))
            try identity.generate()
            print("Created \(identity.certificate.path) and \(identity.privateKey.path).")
            print("Back these up. Without them, changing a supervised phone means erasing it.")
        }
    }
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

        @Flag(help: "Leave the phone's home screen arrangement as it is.")
        var keepArrangement = false

        func run() throws {
            let config = try options.load()
            let identity = Identity.standard
            guard identity.exists else {
                throw ValidationError("No supervision identity in \(Identity.directory.path).")
            }
            let result = try Applier.apply(config, with: Cfgutil(identity: identity), arrange: !keepArrangement)
            print("Applied \(config.name) to \(result.device.name) (iOS \(result.device.osVersion)).")
            for name in result.installed { print("  installed \(name)") }
            for id in result.removed { print("  removed \(id)") }
            if result.arranged { print("  arranged the home screen (the phone can rearrange it freely)") }
            summarize(result.build)
            if let code = result.build.emergencyCode {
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
            let device = try Cfgutil().requireDevice()
            let supervision = device.isSupervised ? "supervised by \(device.organization ?? "unknown")" : "not supervised"
            print("\(device.name) · iOS \(device.osVersion) · \(supervision)")
            let ours = device.stasisProfiles
            if ours.isEmpty { print("No Stasis profiles installed.") }
            for profile in ours { print("  \(profile.name) (\(profile.identifier))") }
        }
    }

    struct Release: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Remove every Stasis profile, restoring the full phone.")

        func run() throws {
            let ids = try Applier.release(with: Cfgutil(identity: Identity.standard))
            print(ids.isEmpty ? "Nothing to remove." : "Removed \(ids.count) Stasis profile(s). The phone is back to normal.")
        }
    }
}
