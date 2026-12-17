import StasisKit
import SwiftUI

// MARK: - Start

struct StartSection: View {
    @Environment(AppModel.self) private var model
    @State private var pending: StasisConfig?

    static let blurbs = [
        "most-minimal": "Calls, texts, and the time. Nothing else on the screen.",
        "essentials": "The everyday tools: maps, camera, calendar, music, wallet. No browser.",
        "productivity": "Essentials plus mail, reminders, files, and only the websites you choose.",
        "no-social-media": "Your phone as it is, minus the feeds. Social apps and sites are gone.",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Start from a bundle, then make it yours.").foregroundStyle(.secondary)
                ForEach((try? Bundles.all()) ?? [], id: \.id) { entry in
                    Button { pending = entry.config } label: {
                        BundleCard(
                            name: entry.config.name, blurb: Self.blurbs[entry.id] ?? "",
                            state: bundleState(for: entry.config))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .confirmationDialog(
            "Start from \(pending?.name ?? "")?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
        ) {
            Button("Use \(pending?.name ?? "")") { if let pending { withAnimation(.snappy) { model.useBundle(pending) } } }
        } message: {
            Text("This replaces your current apps, home screen, and web settings.")
        }
    }

    private func bundleState(for bundle: StasisConfig) -> BundleCard.State {
        if model.config.matchesBundle(bundle) { return .exact }
        if model.config.name == bundle.name { return .modified }
        return .none
    }
}

struct BundleCard: View {
    enum State { case none, exact, modified }
    let name: String
    let blurb: String
    var state: State = .none

    init(name: String, blurb: String, isCurrent: Bool) {
        self.name = name
        self.blurb = blurb
        self.state = isCurrent ? .exact : .none
    }

    init(name: String, blurb: String, state: State) {
        self.name = name
        self.blurb = blurb
        self.state = state
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                Text(blurb).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            switch state {
            case .exact:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
            case .modified:
                Text("Edited")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(.tint.opacity(0.12), in: Capsule())
            case .none:
                EmptyView()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(state != .none ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear)))
        .contentShape(Rectangle())
    }
}

// MARK: - Apps

struct AppsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(AppInfoStore.self) private var infos
    @State private var query = ""
    @State private var results: [AppInfoStore.Info] = []
    @State private var searching = false

    /// Settings always stays; Safari follows the Web section.
    private var choosable: [Catalog.App] {
        Catalog.builtIns.filter { $0.bundleID != Catalog.settings && $0.bundleID != Catalog.safari }
    }

    private var otherApps: [String] {
        model.config.apps.filter { !Catalog.isBuiltIn($0) && Catalog.companion($0) == nil }
    }

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker("Mode", selection: Binding(
                    get: { model.config.mode }, set: { mode in withAnimation(.snappy) { model.setMode(mode) } })
                ) {
                    Text("Keep only these").tag(StasisConfig.Mode.keep)
                    Text("Remove these").tag(StasisConfig.Mode.remove)
                }
                .pickerStyle(.segmented).labelsHidden()
            } footer: {
                Text(model.config.mode == .keep
                     ? "Only the apps you keep are on the phone. Settings always stays."
                     : "Everything stays except the apps you remove. The App Store is locked so new ones can’t slip in.")
            }

            Section(model.config.mode == .keep ? "Apple apps" : "Remove Apple apps") {
                ForEach(choosable, id: \.bundleID) { app in
                    Toggle(isOn: Binding(
                        get: { model.config.apps.contains(app.bundleID) },
                        set: { on in withAnimation(.snappy) { model.setKept(app.bundleID, on) } })
                    ) {
                        Label { Text(app.name) } icon: { AppIcon(bundleID: app.bundleID, size: 22) }
                    }
                }
            }

            // Only offered to keep: removing an app of ours that isn't on the phone means nothing.
            if model.config.mode == .keep, !Catalog.availableCompanions.isEmpty {
                Section {
                    ForEach(Catalog.availableCompanions, id: \.bundleID) { app in
                        Toggle(isOn: Binding(
                            get: { model.config.apps.contains(app.bundleID) },
                            set: { on in withAnimation(.snappy) { model.setKept(app.bundleID, on) } })
                        ) {
                            Label {
                                VStack(alignment: .leading) {
                                    Text(app.name)
                                    Text(app.storeID == nil ? "\(app.summary) Coming to the App Store." : app.summary)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { AppIcon(bundleID: app.bundleID, size: 22) }
                        }
                    }
                } header: {
                    Text("Stasis apps")
                } footer: {
                    Text("Free apps made for a phone like this.")
                }
            }

            Section(model.config.mode == .keep ? "Other apps" : "Remove other apps") {
                ForEach(otherApps, id: \.self) { id in
                    HStack {
                        Label { Text(infos.name(id)) } icon: { AppIcon(bundleID: id, size: 22) }
                        Spacer()
                        Button(role: .destructive) { withAnimation(.snappy) { model.setKept(id, false) } } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                TextField("Search the App Store", text: $query)
                    .onSubmit { Task { await search() } }
                if searching { ProgressView().controlSize(.small) }
                // Apple's own apps show up in search too; they're toggles above, never downloads.
                ForEach(results.filter { !Catalog.isBuiltIn($0.bundleID) && !model.config.apps.contains($0.bundleID) }, id: \.bundleID) { info in
                    HStack {
                        Label {
                            VStack(alignment: .leading) {
                                Text(info.name)
                                if let seller = info.seller { Text(seller).font(.caption).foregroundStyle(.secondary) }
                            }
                        } icon: { AppIcon(bundleID: info.bundleID, size: 22) }
                        Spacer()
                        Button(model.config.mode == .keep ? "Keep" : "Remove") {
                            withAnimation(.snappy) { model.setKept(info.bundleID, true) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { infos.load(choosable.map(\.bundleID) + otherApps) }
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { results = []; return }
        searching = true
        results = await infos.search(term)
        searching = false
    }
}

// MARK: - Web

struct WebSection: View {
    @Environment(AppModel.self) private var model
    @State private var newSite = ""

    private static let levels: [(Web.Level, String, String)] = [
        (.off, "Off", "No browser. Links inside apps open only the sites below."),
        (.allowedSites, "Allowed sites", "Safari opens only the sites you list. Your bank, a school portal, a recipe site."),
        (.filtered, "Filtered", "Normal web, minus the sites you block and adult content."),
        (.open, "Open", "No web limits. Apps are the only focus."),
    ]

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Web") {
                Picker("Level", selection: $model.config.web.level) {
                    ForEach(Self.levels, id: \.0) { level, title, detail in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(level)
                    }
                }
                .pickerStyle(.radioGroup).labelsHidden()
            }

            switch model.config.web.level {
            case .off, .allowedSites:
                siteList("Allowed sites", sites: $model.config.web.sites, placeholder: "www.example.com")
            case .filtered:
                siteList("Blocked sites", sites: $model.config.web.blocked, placeholder: "example.com")
            case .open:
                EmptyView()
            }

            if model.config.web.level != .open {
                Section {
                    Toggle("Emergency access", isOn: $model.config.web.emergencyAccess)
                    if model.savedEmergencyCode != nil {
                        Button("Show Current Emergency Card…") { model.showEmergencyCard = true }
                    }
                } footer: {
                    Text("Stasis gives you a code to write on a card. In an emergency, removing the Stasis · Web profile in Settings with that code reopens the web until you’re back at this Mac.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func siteList(_ title: String, sites: Binding<[String]>, placeholder: String) -> some View {
        Section(title) {
            ForEach(sites.wrappedValue, id: \.self) { site in
                HStack {
                    Text(site)
                    Spacer()
                    Button { sites.wrappedValue.removeAll { $0 == site } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                }
            }
            TextField("Add a site", text: $newSite, prompt: Text(placeholder))
                .onSubmit {
                    let site = normalized(newSite)
                    if !site.isEmpty, !sites.wrappedValue.contains(site) { sites.wrappedValue.append(site) }
                    newSite = ""
                }
        }
    }

    private func normalized(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return "" }
        guard model.config.web.level != .filtered else { return trimmed }
        let url = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        return url.hasSuffix("/") ? url : url + "/"
    }
}

// MARK: - Touches

struct TouchesSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                TextField("Setup name", text: $model.config.name, prompt: Text("Essentials"))
            } footer: {
                Text("Shown in Stasis and when exporting this setup to share or back up.")
            }
            Section {
                TextField("Lock screen line", text: Binding(
                    get: { model.config.touches.lockScreenFootnote ?? "" },
                    set: { model.config.touches.lockScreenFootnote = $0.isEmpty ? nil : $0 }),
                    prompt: Text("If found, call 555 0100"))
            } footer: {
                Text("A short line at the bottom of the lock screen. Contact info, a phrase you like, or nothing.")
            }
            Section {
                Toggle("No badges", isOn: $model.config.touches.quietBadges)
            } footer: {
                Text("No red dots, except on Phone, Messages, and FaceTime.")
            }
            Section("Wallpaper") {
                Text("Yours to change any time on the phone. Stasis never locks it.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
