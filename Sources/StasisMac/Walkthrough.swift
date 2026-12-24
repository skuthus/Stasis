import AppKit
import StasisKit
import SwiftUI

// Building blocks for the guided flows (welcome, setup, stopping). Every action names the screen
// it happens on, uses the exact words shown there in bold, and does one thing per line.

/// Where an action happens, so people always know which screen to look at.
enum Place {
    case mac, iPhone

    var label: String { self == .mac ? "On your Mac" : "On your iPhone" }
    var symbol: String { self == .mac ? "laptopcomputer" : "iphone" }
}

/// A numbered list of actions on one device. Steps accept **bold** for on-screen labels.
struct Instructions: View {
    let place: Place
    let steps: [LocalizedStringKey]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(place.label, systemImage: place.symbol)
                .font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
            ForEach(steps.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(i + 1)")
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(.tint))
                    Text(steps[i]).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// What Stasis is doing or waiting for right now.
struct StatusLine: View {
    enum Kind { case waiting, done, warning }
    let kind: Kind
    let text: LocalizedStringKey

    init(_ kind: Kind, _ text: LocalizedStringKey) {
        self.kind = kind
        self.text = text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch kind {
            case .waiting: ProgressView().controlSize(.small)
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            Text(text).foregroundStyle(kind == .waiting ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
    }
}

/// A boxed note for the things people must not miss.
struct Callout: View {
    enum Tone { case info, caution, danger }
    let tone: Tone
    let text: LocalizedStringKey

    init(_ tone: Tone, _ text: LocalizedStringKey) {
        self.tone = tone
        self.text = text
    }

    private var color: Color { [.info: Color.blue, .caution: .orange, .danger: .red][tone]! }
    private var symbol: String {
        [.info: "info.circle.fill", .caution: "exclamationmark.triangle.fill", .danger: "exclamationmark.octagon.fill"][tone]!
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Something done on the phone that Stasis can't see, ticked off by hand.
struct CheckItem: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Binding var done: Bool

    var body: some View {
        Button { withAnimation(.snappy) { done.toggle() } } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A large choice button with a symbol, used where the person picks a path.
struct ChoiceCard: View {
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol).font(.title).foregroundStyle(.tint).frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The shared frame: where you are, the step, and Back / Cancel / the next action.
struct WalkthroughFrame<Content: View, Primary: View>: View {
    @Environment(AppModel.self) private var model
    let progress: (step: Int, of: Int)?
    let title: String
    var back: (() -> Void)?
    var cancelTitle = "Cancel"
    let cancel: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var primary: Primary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if let progress {
                    Text("Step \(progress.step) of \(progress.of)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    ProgressView(value: Double(progress.step), total: Double(progress.of)).tint(.accentColor)
                }
                Text(title).font(.title.weight(.semibold))
            }
            .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content
                    // Shown here, not as the main window's alert, which would wait until this sheet closes.
                    if let error = model.error {
                        VStack(alignment: .leading, spacing: 8) {
                            Callout(.danger, "Something went wrong: \(error)")
                            Button("Dismiss") { model.error = nil }
                        }
                    }
                }
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 10) {
                if let back { Button("Back", action: back) }
                Button(cancelTitle, action: cancel).keyboardShortcut(.cancelAction)
                Spacer()
                if let busy = model.busy {
                    ProgressView().controlSize(.small)
                    Text(busy).foregroundStyle(.secondary)
                }
                primary
            }
            .padding(16)
        }
        .frame(width: 640, height: 660)
    }
}

/// Getting Apple Configurator's command-line tools, with a live check.
struct ConfiguratorSetup: View {
    @Environment(AppModel.self) private var model
    static let appStore = URL(string: "macappstore://apps.apple.com/app/id1037126344")!

    var body: some View {
        if model.toolsInstalled {
            StatusLine(.done, "Apple Configurator’s tools are installed.")
        } else {
            Text("Stasis uses **Apple Configurator**, Apple’s free app for setting up iPhones, to talk to your phone. It needs one extra part installed.")
                .fixedSize(horizontal: false, vertical: true)
            Instructions(place: .mac, steps: [
                "Click **Get Apple Configurator** below. The Mac App Store opens.",
                "Click **Get**, then **Install**. Sign in with your Apple Account if asked.",
                "Open **Apple Configurator** from the App Store or your Applications folder.",
                "In the menu bar at the top of the screen, click **Apple Configurator**, then **Install Automation Tools…**",
                "Enter your Mac’s password and click **Install**.",
                "Quit Apple Configurator and come back here.",
            ])
            HStack {
                Button("Get Apple Configurator") { NSWorkspace.shared.open(Self.appStore) }
                Spacer()
                StatusLine(.waiting, "Waiting for the tools…")
            }
        }
    }
}

/// Backing up the iPhone before it's erased, used by setup and by removing Stasis.
struct BackupSteps: View {
    var body: some View {
        Instructions(place: .iPhone, steps: [
            "Connect to Wi-Fi and keep the iPhone plugged in.",
            "Open **Settings** and tap your name at the top.",
            "Tap **iCloud**, then **iCloud Backup**.",
            "Turn on **Back Up This iPhone** if it’s off.",
            "Tap **Back Up Now** and wait until it finishes. When it’s done, it shows the time of your last backup.",
        ])
        Callout(.caution, "A few apps keep their data outside the backup. Before you erase, check them: **WhatsApp** has its own (WhatsApp › Settings › Chats › Chat Backup), **Signal** doesn’t back up to iCloud, **authenticator apps** need their sign-in codes synced or exported, and **banking apps** usually ask you to sign in again afterwards.")
        DisclosureGroup("Not enough iCloud space? Back up to this Mac instead") {
            Instructions(place: .mac, steps: [
                "Open **Finder** and click your iPhone in the sidebar.",
                "Choose **Back up all of the data on your iPhone to this Mac**.",
                "Tick **Encrypt local backup** so Health data, saved passwords, and Wi-Fi settings are included.",
                "Click **Back Up Now** and wait until it finishes.",
                "When you restore later, choose **From Mac or PC** instead of From iCloud Backup.",
            ])
            .padding(.top, 6)
        }
    }
}

/// Erasing on the iPhone itself, so the person decides about their eSIM on the phone.
struct EraseSteps: View {
    var body: some View {
        Instructions(place: .iPhone, steps: [
            "Open **Settings**.",
            "Tap **General**.",
            "Scroll to the bottom and tap **Transfer or Reset iPhone**.",
            "Tap **Erase All Content and Settings**, then **Continue**.",
            "If it asks about your **eSIM**, choose to **keep** it, so your phone number keeps working. A physical SIM card just stays in the phone.",
            "Enter your passcode, and your Apple Account password if it asks. That pauses Find My until you sign back in.",
            "Wait while it erases. Keep the cable plugged in.",
        ])
    }
}

extension AppModel.PhoneWait {
    var hint: LocalizedStringKey {
        switch self {
        case .locked: "Your iPhone locked itself. Unlock it so Stasis can update the Get icons."
        case .busy: "Apple Configurator is using your iPhone. Quit Apple Configurator so Stasis can update the Get icons."
        }
    }
}
