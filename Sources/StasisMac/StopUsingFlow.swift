import StasisKit
import SwiftUI

/// Stopping, guided: take a break (limits off, still linked) or remove Stasis completely (erase).
struct StopUsingFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .choose
    @State private var backedUp = false
    @State private var phoneName = "your iPhone"
    @State private var phoneECID: String?

    enum Step {
        case choose, pause, paused, removeLimits, backup, erase, removed

        var title: String {
            switch self {
            case .choose: "Stop using Stasis"
            case .pause: "Take a break"
            case .paused: "Stasis is off"
            case .removeLimits: "Remove the limits"
            case .backup: "Back up the iPhone"
            case .erase: "Erase the iPhone"
            case .removed: "Set it up as a normal iPhone"
            }
        }

        /// The removal path is four steps; the break is one action.
        var progress: (Int, Int)? {
            switch self {
            case .removeLimits: (1, 4)
            case .backup: (2, 4)
            case .erase: (3, 4)
            case .removed: (4, 4)
            default: nil
            }
        }
    }

    var body: some View {
        WalkthroughFrame(
            progress: step.progress, title: step.title, back: back,
            cancelTitle: step == .paused || step == .removed ? "Close" : "Cancel", cancel: { dismiss() }
        ) {
            switch step {
            case .choose: choose
            case .pause: pause
            case .paused: paused
            case .removeLimits: removeLimits
            case .backup: backup
            case .erase: erase
            case .removed: removed
            }
        } primary: {
            primary
        }
        .onAppear {
            phoneName = model.device?.name ?? phoneName
            phoneECID = model.device?.ecid
        }
        .onChange(of: model.device) { noticeErase() }
    }

    // MARK: Steps

    private var choose: some View {
        Group {
            Text("Choose how you’d like to stop. Either way, the iPhone needs to stay plugged into this Mac until you’re done here.")
                .fixedSize(horizontal: false, vertical: true)
            ChoiceCard(
                symbol: "pause.circle", title: "Take a break",
                detail: "Turns off every Stasis limit. Your apps, photos, and settings stay. The iPhone stays linked to this Mac, so you can turn Stasis back on any time without erasing."
            ) { step = .pause }
            ChoiceCard(
                symbol: "xmark.circle", title: "Remove Stasis completely",
                detail: "Back up, erase, and restore, so it’s an ordinary iPhone again with no link to this Mac. Your photos, messages, and apps come back from the backup."
            ) { step = model.device?.stasisProfiles.isEmpty == false ? .removeLimits : .backup }
        }
    }

    private var pause: some View {
        Group {
            Instructions(place: .iPhone, steps: ["Keep it plugged in and unlocked."])
            Instructions(place: .mac, steps: ["Click **Turn Off Limits** below.", "Wait a few seconds."])
            Text("What changes").font(.headline).padding(.top, 4)
            bullet("Hidden apps come back on the home screen or in the App Library.")
            bullet("The App Store and the web open up again.")
            bullet("Deleting apps works again.")
            Callout(.info, "Your emergency card stops mattering while Stasis is off. When you lock again, you get a new code and a new card.")
        }
    }

    private var paused: some View {
        Group {
            StatusLine(.done, "Stasis’s limits are off on \(phoneName).")
            Instructions(place: .iPhone, steps: ["You can unplug it now."])
            Text("To turn Stasis back on").font(.headline).padding(.top, 4)
            Instructions(place: .mac, steps: [
                "Plug the iPhone into this Mac and open Stasis.",
                "Click **Lock iPhone** at the bottom of the window.",
            ])
        }
    }

    private var removeLimits: some View {
        Group {
            Text("First, Stasis turns off its limits, so your backup is an ordinary one and nothing from Stasis comes back with it.")
                .fixedSize(horizontal: false, vertical: true)
            Instructions(place: .iPhone, steps: ["Keep it plugged in and unlocked."])
            Instructions(place: .mac, steps: ["Click **Turn Off Limits** below.", "Wait a few seconds."])
        }
    }

    private var backup: some View {
        Group {
            Text("Ending Stasis means erasing your iPhone, the only way to unlink it from this Mac. A fresh backup brings everything back afterwards, now without Stasis.")
                .fixedSize(horizontal: false, vertical: true)
            BackupSteps()
            CheckItem(title: "My backup has finished", detail: "Tick this when the backup shows today’s time.", done: $backedUp)
        }
    }

    private var erase: some View {
        Group {
            Callout(.danger, "Only erase once your backup has finished. Erasing deletes **everything** on the iPhone until you restore.")
            EraseSteps()
            StatusLine(.waiting, "Waiting for the iPhone to restart and show **Hello**. Stasis moves on by itself.")
            Button("My iPhone is showing Hello") { finishRemoval() }
                .buttonStyle(.link)
        }
    }

    private var removed: some View {
        Group {
            StatusLine(.done, "Stasis is gone from \(phoneName). It’s no longer linked to this Mac.")
            Instructions(place: .iPhone, steps: [
                "Follow the setup screens from **Hello**, as you would with any iPhone.",
                "If it asks for your Apple Account password, enter it. That’s Find My, and it’s normal.",
                "On **Transfer Your Apps & Data**, choose **From iCloud Backup** and pick the backup you just made. Kept a copy on your Mac from before Stasis? Choose **From Mac or PC** to get your phone back exactly as it was.",
                "Keep it on Wi-Fi and plugged in until your Home Screen appears and your apps finish downloading.",
            ])
            Text("You can unplug the iPhone now.").foregroundStyle(.secondary)
        }
    }

    private func bullet(_ text: LocalizedStringKey) -> some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: "circle.fill").font(.system(size: 5)).foregroundStyle(.secondary)
        }
    }

    // MARK: Navigation

    @ViewBuilder private var primary: some View {
        switch step {
        case .choose:
            EmptyView()
        case .pause:
            Button("Turn Off Limits") { Task { if await model.release() { step = .paused } } }
                .buttonStyle(.borderedProminent).disabled(model.device == nil || model.busy != nil).keyboardShortcut(.defaultAction)
        case .removeLimits:
            Button("Turn Off Limits") { Task { if await model.release() { step = .backup } } }
                .buttonStyle(.borderedProminent).disabled(model.device == nil || model.busy != nil).keyboardShortcut(.defaultAction)
        case .backup:
            Button("Continue") { step = .erase }.disabled(!backedUp).keyboardShortcut(.defaultAction)
        case .erase:
            EmptyView()
        case .paused, .removed:
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
    }

    private var back: (() -> Void)? {
        switch step {
        case .pause, .removeLimits: { step = .choose }
        case .backup where model.device?.stasisProfiles.isEmpty != false: { step = .choose }
        default: nil
        }
    }

    /// The erased phone comes back unactivated on its Hello screen.
    private func noticeErase() {
        guard step == .erase, let device = model.device, !device.isActivated else { return }
        finishRemoval()
    }

    private func finishRemoval() {
        if let phoneECID { model.forget(phoneECID) }
        step = .removed
    }
}
