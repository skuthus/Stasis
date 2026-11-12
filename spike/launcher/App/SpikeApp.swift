import SwiftUI

@main
struct SpikeApp: App {
    @Environment(\.scenePhase) private var phase
    /// A plain black screen covers the app whenever it isn't opened on purpose, so a bounce reads as a
    /// transition: black launch screen, black snapshot when iOS brings us forward, then the target app.
    @State private var curtain = true
    @State private var bouncing = false

    init() { SpikeLog.write("app launched") }

    var body: some Scene {
        WindowGroup {
            ZStack {
                ProbeView()
                if curtain { Color.black.ignoresSafeArea() }
            }
            .statusBarHidden(curtain)
            // Method C, the bounce: the widget opened us with lspike://open?u=<target>; pass it on.
            // Anything else arriving here means iOS routed a widget link through us instead of opening it.
            .onOpenURL { url in
                SpikeLog.write("app got URL", url.absoluteString)
                guard let target = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "u" })?.value.flatMap(URL.init(string:))
                else { return }
                bouncing = true
                curtain = true
                UIApplication.shared.open(target) { ok in SpikeLog.write("C bounce opened", "\(target.absoluteString) ok=\(ok)") }
            }
        }
        .onChange(of: phase) { _, phase in
            SpikeLog.write("app phase", "\(phase)")
            switch phase {
            // The URL arrives before we turn active, so an active app that isn't bouncing was opened on purpose.
            case .active: if !bouncing { curtain = false }
            // Black before iOS takes the snapshot it animates from next time.
            case .background: curtain = true; bouncing = false
            default: break
            }
        }
    }
}

/// Tap each row: the app tries the scheme and records whether iOS opened something.
struct ProbeView: View {
    @State private var results: [String: Bool] = [:]

    var body: some View {
        NavigationStack {
            List {
                Section("Round two") { rows(Target.secondGuesses) }
                Section("Apple apps") { rows(Target.apple) }
                Section("Your apps") { rows(Target.thirdParty) }
                Section {
                    Button("Clear results") { results = [:]; SpikeLog.clear() }
                } footer: {
                    Text("Tap a row. If the app opens, come back and the row shows a check. A cross means iOS refused the scheme. Every tap is logged for the Mac to read.")
                }
            }
            .navigationTitle("Scheme probe")
        }
    }

    private func rows(_ targets: [Target]) -> some View {
        ForEach(targets) { target in
            Button {
                UIApplication.shared.open(target.url) { ok in
                    results[target.id] = ok
                    SpikeLog.write("probe", "\(target.name) \(target.url.absoluteString) ok=\(ok)")
                }
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(target.name).foregroundStyle(.primary)
                        Text(target.url.absoluteString).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    switch results[target.id] {
                    case true?: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    case false?: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                    case nil: EmptyView()
                    }
                }
            }
        }
    }
}
