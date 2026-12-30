import Foundation
import Testing
@testable import StasisKit

@Suite struct CfgutilParsing {
    @Test func parsesSingleSupervisedDeviceAndProfiles() throws {
        let json: [String: Any] = [
            "Output": [
                "0x1234": [
                    "name": "Skyler’s iPhone",
                    "firmwareVersion": "27.2.1",
                    "activationState": "Activated",
                    "isSupervised": true,
                    "organizationName": "Stasis",
                    "configurationProfiles": [
                        ["identifier": "app.stasis.core", "displayName": "Stasis · Core"],
                        ["identifier": "com.example.other", "displayName": "Other"],
                    ],
                ],
            ],
        ]
        let device = try #require(try Cfgutil.parseDevice(from: json))
        #expect(device.ecid == "0x1234")
        #expect(device.name == "Skyler’s iPhone")
        #expect(device.osVersion == "27.2.1")
        #expect(device.isActivated)
        #expect(device.isSupervised)
        #expect(device.organization == "Stasis")
        #expect(!device.pairingProhibited)
        #expect(device.stasisProfiles.map(\.identifier) == ["app.stasis.core"])
    }

    @Test func detectsPairingProhibitedAndUnactivated() throws {
        let json: [String: Any] = [
            "Output": [
                "0xABCD": [
                    "activationState": "Unactivated",
                ],
                "Errors": [
                    "0xABCD": [
                        "isSupervised": ["Message": "Pairing is prohibited by a policy on the device."],
                    ],
                ],
            ],
        ]
        let device = try #require(try Cfgutil.parseDevice(from: json))
        #expect(!device.isActivated)
        #expect(device.pairingProhibited)
    }

    @Test func rejectsMultipleDevicesWhenUntargetedAndSelectsWhenTargeted() throws {
        let json: [String: Any] = [
            "Output": [
                "0x1": ["name": "iPhone"],
                "0x2": ["name": "iPad"],
            ],
        ]
        #expect(throws: CfgutilError.multipleDevices(2)) {
            _ = try Cfgutil.parseDevice(from: json)
        }
        let targeted = try #require(try Cfgutil.parseDevice(from: json, ecid: "0x1"))
        #expect(targeted.name == "iPhone")
    }

    @Test func parsesInstalledAppsInStringAndDictionaryShapes() throws {
        let json: [String: Any] = [
            "Output": [
                "0x1": [
                    "installedApps": [
                        "com.example.one",
                        ["bundleIdentifier": "com.example.two"],
                        ["CFBundleIdentifier": "com.example.three"],
                    ],
                ],
            ],
        ]
        let apps = try Cfgutil.parseInstalledApps(from: json, ecid: "0x1")
        #expect(apps == ["com.example.one", "com.example.two", "com.example.three"])
    }

    @Test func classifiesKnownCfgutilErrors() {
        #expect(Cfgutil.classifyError("cfgutil: error: Failed (NotNow)") == .phoneLocked)
        #expect(Cfgutil.classifyError("cfgutil: error: Device is already in use") == .deviceBusy)
        #expect(Cfgutil.classifyError("info line\ncfgutil: error: Something broke\n") == .failed("cfgutil: error: Something broke"))
        #expect(CfgutilError.phoneLocked.localizedDescription == CfgutilError.phoneLocked.description)
    }

    @Test func parsesSupportedSkipFlagsFromPrepareHelp() {
        let help = """
        OPTIONS:
            --skip-all
            --skip-language
            --skip-siri
            --skip-apple-intelligence
            --skip-restore
        """
        let flags = Cfgutil.parseSupportedSkipFlags(from: help)
        #expect(flags == ["language", "siri", "apple-intelligence", "restore"])
        #expect(!flags.contains("all"))
        #expect(!flags.contains("liquid-glass"))
    }

    /// Stands in for cfgutil, which refuses a layout naming an app the phone lacks unless forced.
    @Test func arrangingAllowsAppsMissingFromThePhone() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "stasis-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = folder.appending(path: "cfgutil")
        let script = """
        #!/bin/sh
        case " $* " in
          *" set-icon-layout --force "*) exit 0 ;;
          *) echo "cfgutil: error: unknown app: com.apple.camera" >&2; exit 1 ;;
        esac
        """
        #expect(FileManager.default.createFile(
            atPath: tool.path, contents: Data(script.utf8), attributes: [.posixPermissions: 0o755]))
        var cfgutil = Cfgutil(identity: Identity.standard, ecid: "0x1")
        cfgutil.executable = tool
        try cfgutil.setIconLayout(folder.appending(path: "layout.json"))
    }
}
