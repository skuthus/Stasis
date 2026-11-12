import StasisKit
import SwiftUI

/// Walks a spare iPhone from "plugged in" to "locked": check, erase, supervise, set up, lock.
struct SetupFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(AppInfoStore.self) private var infos
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .check
    @State private var forbidPairing = true
    @State private var installed: Set<String> = []
    @State private var shortcutsFor: [String]?

    enum Step: Int, CaseIterable {
        case check, erase, supervise, phone, lock
        var title: String {
            ["Check", "Erase", "Supervise", "Set up the phone", "Lock"][rawValue]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            steps
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch step {
                    case .check: check
                    case .erase: erase
                    case .supervise: supervise
                    case .phone: phone
                    case .lock: lock
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if let busy = model.busy {
                    ProgressView().controlSize(.small)
                    Text(busy).foregroundStyle(.secondary)
                }
                primary
            }
            .padding(16)
        }
        .frame(width: 600, height: 560)
        .onAppear(perform: skipAhead)
        .onChange(of: model.device) { skipAhead() }
    }

    private var steps: some View {
        HStack(spacing: 18) {
            ForEach(Step.allCases, id: \.self) { s in
                HStack(spacing: 6) {
                    Image(systemName: s.rawValue < step.rawValue ? "checkmark.circle.fill" : s == step ? "circle.inset.filled" : "circle")
                        .foregroundStyle(s.rawValue <= step.rawValue ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    Text(s.title).font(.callout).foregroundStyle(s == step ? .primary : .secondary)
                }
            }
        }
        .padding(16)
    }

    // MARK: Steps

    private var check: some View {
        Group {
            Text("Before we start").font(.title2.weight(.semibold))
            Text("Stasis works with a spare iPhone and a cable. Setting it up erases the phone, so use one with nothing on it you need.")
                .foregroundStyle(.secondary)
            CheckRow(ok: Cfgutil.isInstalled, title: "Apple Configurator’s tools",
                     detail: Cfgutil.isInstalled ? "Installed." : "Install Apple Configurator from the Mac App Store, open it, and choose Apple Configurator › Install Automation Tools.")
            CheckRow(ok: model.identity.exists, title: "Supervision identity",
                     detail: model.identity.exists
                        ? "Ready. It lives in ~/.stasis. Back it up: without it, changing the phone means erasing it."
                        : "The certificate that lets this Mac manage the phone. Stasis makes one for you.") {
                if !model.identity.exists { Button("Create") { Task { await model.createIdentity() } } }
            }
            CheckRow(ok: model.device != nil, title: "iPhone",
                     detail: model.device.map { "\($0.name) · iOS \($0.osVersion)" } ?? "Plug it in, unlock it, and tap Trust if it asks.")
        }
    }

    private var erase: some View {
        Group {
            Text("Erase the iPhone").font(.title2.weight(.semibold))
            if model.device?.isSupervised == true {
                Text("This iPhone is supervised by another Mac or an older Stasis setup, so it starts fresh.")
                    .foregroundStyle(.secondary)
            }
            Text("On the iPhone, open Settings › General › Transfer or Reset iPhone › Erase All Content and Settings.")
            Text("If Find My is on, the phone asks for your Apple Account password first. That’s expected, and Find My comes back on during setup.")
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for the phone to restart to its Hello screen…").foregroundStyle(.secondary)
            }
        }
    }

    private var supervise: some View {
        Group {
            Text("Supervise").font(.title2.weight(.semibold))
            Text("Stasis activates the phone, makes this Mac its supervisor, and skips the setup screens. It takes about a minute. Leave the phone on its Hello screen.")
                .foregroundStyle(.secondary)
            Toggle(isOn: $forbidPairing) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Only pair with this Mac")
                    Text("Any computer the phone trusts could undo Stasis. With this on, the phone trusts only this Mac. It also means no backups or syncing with other computers.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var otherApps: [String] {
        model.config.mode == .keep
            ? model.config.apps.filter { id in !Catalog.builtIns.contains { $0.bundleID == id } }
            : []
    }

    private var phone: some View {
        let others = otherApps
        return Group {
            Text("Set up the phone").font(.title2.weight(.semibold))
            Text("On the iPhone:").foregroundStyle(.secondary)
            Label("Finish any setup screens that still show.", systemImage: "1.circle")
            Label("In Settings, sign in with your Apple Account and check that Find My is on.", systemImage: "2.circle")
            if !others.isEmpty {
                Label("Tap each “Get” icon on the phone’s home screen, then Get in the App Store. Sign in to each app once it’s installed.", systemImage: "3.circle")
                ForEach(others, id: \.self) { id in
                    HStack {
                        AppIcon(bundleID: id, size: 24)
                        Text(infos.name(id))
                        Spacer()
                        Image(systemName: installed.contains(id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(installed.contains(id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    }
                    .padding(.leading, 28)
                }
            }
            Text("Once you lock, the App Store is gone, so install everything first.").font(.caption).foregroundStyle(.secondary)
        }
        .task { await followInstalls() }
    }

    /// Watches installs and keeps one "Get" icon per app still missing.
    private func followInstalls() async {
        while !Task.isCancelled, step == .phone {
            installed = await model.installedApps()
            let remaining = otherApps.filter { !installed.contains($0) }
            if remaining != shortcutsFor {
                shortcutsFor = remaining
                await model.updateSetupIcons(await infos.setupApps(for: remaining))
            }
            try? await Task.sleep(for: .seconds(4))
        }
    }

    private var lock: some View {
        Group {
            Text("Ready to lock").font(.title2.weight(.semibold))
            Text("Stasis puts \(model.config.name) on the phone: only your apps, starting where you placed them, with the web \(webSummary).")
                .foregroundStyle(.secondary)
            Text("You can change anything later from this Mac.").foregroundStyle(.secondary)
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
        case .check:
            Button("Continue") { advance() }
                .disabled(!Cfgutil.isInstalled || !model.identity.exists || model.device == nil || model.busy != nil)
                .keyboardShortcut(.defaultAction)
        case .erase:
            EmptyView()
        case .supervise:
            Button("Supervise") {
                Task { if await model.supervise(forbidPairing: forbidPairing) { step = .phone } }
            }
            .disabled(model.busy != nil).keyboardShortcut(.defaultAction)
        case .phone:
            Button("Continue") { step = .lock }.keyboardShortcut(.defaultAction)
        case .lock:
            Button("Lock iPhone") {
                Task {
                    await model.apply()
                    if model.lockedSummary != nil { dismiss() }
                }
            }
            .buttonStyle(.borderedProminent).disabled(model.busy != nil).keyboardShortcut(.defaultAction)
        }
    }

    private func advance() {
        guard let device = model.device else { return }
        step = model.isOurs(device) ? .phone : device.isActivated ? .erase : .supervise
    }

    /// Follows the phone: once it's erased, move on without a click.
    private func skipAhead() {
        guard let device = model.device else { return }
        if step == .erase, !device.isActivated { step = .supervise }
        if step == .supervise, model.isOurs(device) { step = .phone }
    }
}

private struct CheckRow<Accessory: View>: View {
    let ok: Bool
    let title: String
    let detail: String
    @ViewBuilder var accessory: Accessory

    init(ok: Bool, title: String, detail: String, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.ok = ok
        self.title = title
        self.detail = detail
        self.accessory = accessory()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            accessory
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
