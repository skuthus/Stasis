import StasisKit
import SwiftUI

/// Walks a person's own iPhone from "plugged in" to "locked": save what matters, erase, link,
/// set up fresh, lock. It says exactly what to do on which screen.
struct SetupFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(AppInfoStore.self) private var infos
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .start
    @State private var forbidPairing = true
    @State private var installed: Set<String> = []
    @State private var shortcutsFor: [String]?
    @State private var identitySheet: AppModel.IdentitySheet?
    @State private var phoneDone: Set<PhoneTask> = []
    @State private var backedUp = false

    enum Step: Int, CaseIterable {
        case start, connect, backup, erase, link, phone, lock
        var title: String {
            ["Get ready", "Connect your iPhone", "Save what matters", "Erase your iPhone", "Link it to this Mac",
             "Set up your iPhone", "Lock it"][rawValue]
        }
    }

    enum PhoneTask: Hashable { case homeScreen, findMy, appSignIn }

    var body: some View {
        WalkthroughFrame(
            progress: (step.rawValue + 1, Step.allCases.count), title: step.title, back: back, cancel: { dismiss() }
        ) {
            switch step {
            case .start: start
            case .connect: connect
            case .backup: backup
            case .erase: erase
            case .link: link
            case .phone: phone
            case .lock: lock
            }
        } primary: {
            primary
        }
        .onChange(of: model.device) { followPhone() }
        .sheet(item: $identitySheet) { IdentityBackupSheet(mode: $0) }
    }

    // MARK: Steps

    private var start: some View {
        Group {
            Text("This takes about 45 minutes. At every step, Stasis shows what to do on your Mac and what to do on your iPhone, and waits for you.")
                .fixedSize(horizontal: false, vertical: true)
            Callout(.info, "Setting up **erases your iPhone** so it starts empty, with only what you choose. Your photos, messages, and contacts come back from iCloud when you sign in. The next steps make sure nothing you need is left behind.")

            Text("Apple’s helper").font(.headline).padding(.top, 4)
            ConfiguratorSetup()

            Text("Your Stasis key").font(.headline).padding(.top, 4)
            if model.hasIdentity {
                StatusLine(.done, model.identityBackedUp ? "Your Stasis key is ready, and backed up." : "Your Stasis key is ready.")
            } else {
                Text("Stasis keeps a key on this Mac that lets it manage your iPhone. It makes one when you click **Continue**.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("I already have a Stasis key backup from another Mac…") { identitySheet = .restore }
                    .buttonStyle(.link)
            }
        }
    }

    private var connect: some View {
        Group {
            Instructions(place: .iPhone, steps: [
                "Plug the iPhone into this Mac with its cable.",
                "Turn it on and unlock it, if it isn’t already.",
                "If it asks **Trust This Computer?**, tap **Trust** and enter the iPhone’s passcode.",
            ])
            Text("Already erased and showing **Hello**? That’s fine too. Just plug it in.")
                .foregroundStyle(.secondary)
            if let device = model.device {
                StatusLine(.done, "Found **\(device.name)**. Click **Continue**.")
            } else {
                StatusLine(.waiting, "Looking for your iPhone…")
            }
        }
    }

    private var backup: some View {
        Group {
            Text("Your iPhone is erased in the next step and starts empty. First, make sure what you want on your Stasis phone is synced, and keep a full backup on this Mac in case you ever want to undo Stasis.")
                .fixedSize(horizontal: false, vertical: true)
            Instructions(place: .iPhone, steps: [
                "Open **Settings**, tap your name at the top, then tap **iCloud** › **See All**.",
                "Turn on everything you want back on the fresh phone: **Photos**, **Messages in iCloud**, **Contacts**, **Notes**, **Health**, **Passwords & Keychain**, and **iCloud Drive**.",
                "Move any notes or files stored under **On My iPhone** into **iCloud**, and keep the phone on Wi-Fi until Photos and Messages finish uploading.",
            ])
            Callout(.caution, "Anything not in iCloud won’t return on the fresh phone—check **Photos** and **Messages** if you’re on the free 5 GB iCloud tier. Also check: **WhatsApp** (*Settings › Chats › Chat Backup*), **Signal** (no iCloud backup—transfer or back up in-app), **authenticator apps & work/bank tokens** (sync or save recovery codes), **Apple Wallet transit cards**, and **unpair an Apple Watch** in the Watch app first so it backs up cleanly.")
            Text("Recommended: back up your iPhone to this Mac").font(.headline).padding(.top, 4)
            Text("If you ever undo Stasis and want your old phone back exactly as it was, restore from this backup. Keep it on this Mac—iCloud only keeps your latest backup, which becomes the Stasis phone’s within a day.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Instructions(place: .mac, steps: [
                "Open **Finder** and click your iPhone in the sidebar.",
                "Choose **Back up all of the data on your iPhone to this Mac**.",
                "Tick **Encrypt local backup** and set a password you’ll remember (this includes Health data, saved passwords, and Wi-Fi settings).",
                "Click **Back Up Now** and wait until it finishes.",
                "Click **Manage Backups…**, right-click the backup, and choose **Archive** so a later backup can’t overwrite it.",
            ])
            CheckItem(title: "I’ve backed up and saved what matters", detail: "Tick this when you’re ready to erase.", done: $backedUp)
        }
    }

    private var erase: some View {
        Group {
            if model.device?.isSupervised == true {
                Callout(.info, "This iPhone was set up by another Mac or an older Stasis key, so it needs a fresh start.")
            }
            Callout(.danger, "Only erase once you’ve saved what matters. Erasing deletes **everything** on the iPhone.")
            EraseSteps()
            StatusLine(.waiting, "Waiting for the iPhone to restart and show **Hello**. This can take a few minutes. Stasis moves on by itself.")
            Button("My iPhone is showing Hello") { step = .link }
                .buttonStyle(.link)
        }
    }

    private var link: some View {
        Group {
            Text("Stasis now links the iPhone to this Mac, so only this Mac can change its limits. It also skips setup screens you don’t need, like Screen Time and Siri; you can turn those on later in Settings.")
                .fixedSize(horizontal: false, vertical: true)
            Instructions(place: .iPhone, steps: ["Leave it on the **Hello** screen. Don’t tap anything."])
            Instructions(place: .mac, steps: [
                "Click **Link iPhone** below.",
                "Wait about a minute. Stasis moves to the next step when it’s done.",
            ])
            DisclosureGroup("More options") {
                Toggle(isOn: $forbidPairing) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Only connect to this Mac")
                        Text("Recommended. Any computer the iPhone trusts could remove Stasis; with this on, it trusts only this Mac. It also means no backing up or syncing with other computers. iCloud Backup still works.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    private var otherApps: [String] {
        model.config.mode == .keep
            ? model.config.apps.filter(Catalog.isDownload)
            : []
    }

    private func task(_ task: PhoneTask) -> Binding<Bool> {
        Binding(get: { phoneDone.contains(task) }, set: { if $0 { phoneDone.insert(task) } else { phoneDone.remove(task) } })
    }

    private var phone: some View {
        let others = otherApps
        let remaining = others.filter { !installed.contains($0) }
        return Group {
            Text("Your iPhone is linked and starts fresh. Go through the few setup screens left, then add your apps.")
                .fixedSize(horizontal: false, vertical: true)
            Instructions(place: .iPhone, steps: [
                "Follow the setup screens: join Wi-Fi, then set up Face ID or Touch ID and a passcode.",
                "Sign in with your Apple Account when asked. Your photos, messages, and contacts start coming back from iCloud.",
                "Keep going until you see the Home Screen.",
            ])
            CheckItem(title: "I can see my Home Screen",
                      detail: "Tick this to see what’s next.", done: task(.homeScreen))
            if phoneDone.contains(.homeScreen) {
                CheckItem(title: "Find My is on",
                          detail: "In **Settings**, tap your name, then **Find My**, then **Find My iPhone**, and make sure it’s on.",
                          done: task(.findMy))
                if !others.isEmpty {
                    Text("Install your apps").font(.headline).padding(.top, 4)
                    Text("Each App Store app you chose has a **Get** icon on the Home Screen. Tap one, then tap **Get** in the App Store. Stasis ticks it off here and removes its Get icon.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ForEach(others, id: \.self) { id in
                        HStack {
                            AppIcon(bundleID: id, size: 26)
                            Text(infos.name(id))
                            Spacer()
                            if installed.contains(id) {
                                Label("Installed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Text("Waiting").foregroundStyle(.secondary)
                            }
                        }
                        .font(.callout)
                        .padding(.leading, 6)
                    }
                    if let wait = model.phoneWait {
                        StatusLine(.warning, wait.hint)
                    } else if !remaining.isEmpty {
                        StatusLine(.warning, "\(remaining.count) of your apps aren’t installed yet. You can lock now and add them later with **Apply Changes**.")
                    }
                    CheckItem(title: "I’ve signed in to my apps",
                              detail: "Open each new app once and sign in, so it’s ready when you need it.",
                              done: task(.appSignIn))
                }
            }
        }
        .task(id: phoneDone.contains(.homeScreen)) { await followInstalls() }
    }

    private var lock: some View {
        Group {
            Text("Stasis puts **\(model.config.name)** on the iPhone: only your apps, starting where you placed them, with the web \(webSummary).")
                .fixedSize(horizontal: false, vertical: true)
            Instructions(place: .mac, steps: [
                "Keep the iPhone plugged in and unlocked.",
                "Click **Lock iPhone** below.",
                "Wait a few seconds for the confirmation.",
            ])
            Callout(.info, "Nothing here is permanent. Plug the iPhone in any time to change things, take a break, or remove Stasis.")
        }
    }

    private var webSummary: String {
        switch model.config.web.level {
        case .off: "off"
        case .allowedSites: "limited to your sites"
        case .filtered: "filtered"
        case .open: "open"
        }
    }

    // MARK: Navigation

    @ViewBuilder private var primary: some View {
        switch step {
        case .start:
            Button("Continue") {
                Task {
                    if !model.hasIdentity { await model.createIdentity() }
                    if model.hasIdentity { step = .connect }
                }
            }
            .disabled(!model.toolsInstalled || model.busy != nil)
            .keyboardShortcut(.defaultAction)
        case .connect:
            Button("Continue") { if let device = model.device { step = next(after: device) } }
                .disabled(model.device == nil || model.busy != nil)
                .keyboardShortcut(.defaultAction)
        case .backup:
            Button("Continue") { step = .erase }.disabled(!backedUp).keyboardShortcut(.defaultAction)
        case .erase:
            EmptyView()
        case .link:
            Button("Link iPhone") {
                Task { if await model.supervise(forbidPairing: forbidPairing) { step = .phone } }
            }
            .buttonStyle(.borderedProminent).disabled(model.busy != nil).keyboardShortcut(.defaultAction)
        case .phone:
            Button("Continue") { step = .lock }.keyboardShortcut(.defaultAction)
        case .lock:
            Button("Lock iPhone") {
                Task {
                    if await model.apply(deferSummary: true) { dismiss() }
                }
            }
            .buttonStyle(.borderedProminent).disabled(model.busy != nil).keyboardShortcut(.defaultAction)
        }
    }

    /// Back only where nothing has happened to the phone yet.
    private var back: (() -> Void)? {
        switch step {
        case .connect: { step = .start }
        case .backup: { step = .connect }
        case .erase: { step = .backup }
        default: nil
        }
    }

    /// A phone this Mac already linked skips ahead; one in use is backed up and erased; an erased one links now.
    private func next(after device: Device) -> Step {
        if model.isOurs(device) { return .phone }
        return device.isActivated ? .backup : .link
    }

    /// Follows the phone: once it's erased, or recognized as ours, move on without a click.
    private func followPhone() {
        guard let device = model.device else { return }
        if step == .erase, !device.isActivated { step = .link }
        if step == .link || step == .erase, model.isOurs(device) { step = .phone }
    }

    /// Watches installs and keeps one "Get" icon per app still missing, once the phone is past setup.
    private func followInstalls() async {
        infos.load(otherApps)
        func watching() -> Bool { !Task.isCancelled && step == .phone && phoneDone.contains(.homeScreen) }
        while watching() {
            installed = await model.installedApps()
            let remaining = otherApps.filter { !installed.contains($0) }
            if remaining != shortcutsFor {
                let shortcuts = await infos.setupApps(for: remaining)
                // Re-check after the waits: moving on to Lock must not race an icon update.
                if watching(), await model.updateSetupIcons(shortcuts) { shortcutsFor = remaining }
            }
            try? await Task.sleep(for: .seconds(4))
        }
    }
}
