import StasisKit
import SwiftUI

/// New App Store apps after the phone is locked: open the App Store briefly, one tap per app, lock again.
struct InstallAppsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(AppInfoStore.self) private var infos
    @Environment(\.dismiss) private var dismiss
    let apps: [String]
    @State private var installed: Set<String> = []
    @State private var shortcutsFor: [String]?
    @State private var ready = false
    @State private var openFailed = false
    @State private var finishing = false
    @State private var attempt = 0

    private var remaining: [String] { apps.filter { !installed.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New apps to install").font(.title2.weight(.semibold))
            Text(ready
                 ? "On the phone, tap each “Get” icon on the home screen, then Get in the App Store. Stasis locks the App Store again when you’re done."
                 : openFailed
                     ? "Couldn’t open the App Store on the iPhone."
                     : "Letting the App Store back in for a moment…")
                .foregroundStyle(.secondary)
            ForEach(apps, id: \.self) { id in
                HStack {
                    AppIcon(bundleID: id, size: 28)
                    Text(infos.name(id))
                    Spacer()
                    Image(systemName: installed.contains(id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(installed.contains(id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                }
            }
            if let wait = model.phoneWait {
                StatusLine(.warning, wait.hint)
            }
            if let error = model.error {
                Callout(.danger, "Something went wrong: \(error)")
            }
            Spacer(minLength: 0)
            HStack {
                if let busy = model.busy {
                    ProgressView().controlSize(.small)
                    Text(busy).foregroundStyle(.secondary)
                }
                Spacer()
                if openFailed {
                    Button("Close") { model.error = nil; dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Try Again") { model.error = nil; attempt += 1 }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.busy != nil)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(remaining.isEmpty ? "Lock iPhone" : "Lock Without Them") { Task { await finish() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.busy != nil || !ready)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(28)
        .frame(width: 480, height: 380)
        .interactiveDismissDisabled()
        .task(id: attempt) { await run() }
    }

    private func run() async {
        infos.load(apps)
        openFailed = false
        ready = false
        guard await model.openForInstalls() else {
            openFailed = true
            return
        }
        ready = true
        while !Task.isCancelled, !finishing {
            installed = await model.installedApps()
            if remaining != shortcutsFor {
                let shortcuts = await infos.setupApps(for: remaining)
                // Re-check after the waits: finishing must not race an icon update.
                if !Task.isCancelled, !finishing, await model.updateSetupIcons(shortcuts) { shortcutsFor = remaining }
            }
            try? await Task.sleep(for: .seconds(4))
        }
    }

    /// Applying the real config removes the App Store and the shortcuts together.
    private func finish() async {
        finishing = true
        model.error = nil
        if await model.apply(deferSummary: true) {
            dismiss()
        } else {
            finishing = false
        }
    }
}
