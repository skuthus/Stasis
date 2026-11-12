import AppIntents
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry { let date = Date() }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry()], policy: .never))
    }
}

/// Three ways to open the same apps, one section each, so taps compare side by side.
struct MethodsView: View {
    private let targets = [Target("Music", "music://"), Target("Maps", "maps://"), Target("Todoist", "todoist://")]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            section("A · Link to the app's scheme") { target in
                Link(destination: target.url) { row(target.name) }
            }
            section("B · Button + OpenURLIntent") { target in
                Button(intent: OpenTargetIntent(url: target.url)) { row(target.name) }.buttonStyle(.plain)
            }
            section("C · Bounce through Launcher Spike") { target in
                Link(destination: target.bounceURL) { row(target.name) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func section(_ title: String, @ViewBuilder _ item: @escaping (Target) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 18) { ForEach(targets) { item($0) } }
        }
    }

    private func row(_ name: String) -> some View {
        Text(name).font(.title3.weight(.medium))
    }
}

/// What the real thing might look like: a plain list, opened with whichever method wins.
struct ListView: View {
    @Environment(\.widgetFamily) private var family
    private let targets = [
        Target("Messages", "sms:"), Target("Todoist", "todoist://"), Target("Maps", "maps://"),
        Target("Outlook", "ms-outlook://"), Target("Music", "music://"), Target("1Password", "onepassword://"),
        Target("Calendar", "calshow://"), Target("Claude", "claude://"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 10 : 4) {
            ForEach(targets.prefix(family == .systemLarge ? 8 : 4)) { target in
                let label = Text(target.name.lowercased()).font(.system(size: 26, weight: .regular))
                if target.opensDirectly {
                    Button(intent: OpenTargetIntent(url: target.url)) { label }.buttonStyle(.plain)
                } else {
                    Link(destination: target.bounceURL) { label }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Universal links (https addresses an app claims) through the direct button: if iOS honors them,
/// third-party apps open with no bounce. If not, they fall to Safari, where the Stasis web filter decides.
struct UniversalView: View {
    private let targets = [
        Target("Todoist", "https://app.todoist.com/app/today"),
        Target("Claude", "https://claude.ai/new"),
        Target("HEY Email", "https://app.hey.com/"),
        Target("HEY Calendar", "https://app.hey.com/calendar/"),
        Target("Teams", "https://teams.microsoft.com/l/chat/0/0"),
        Target("1Password", "https://1password.com/open/i/"),
        Target("X", "https://x.com/subscription"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("D · Universal link + button").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(targets) { target in
                Button(intent: OpenTargetIntent(url: target.url)) {
                    Text(target.name.lowercased()).font(.system(size: 22))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct UniversalWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "universal", provider: Provider()) { _ in
            UniversalView().containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Universal links")
        .description("Try opening apps by their web address.")
        .supportedFamilies([.systemLarge])
    }
}

struct MethodsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "methods", provider: Provider()) { _ in
            MethodsView().containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Launch methods")
        .description("Compare three ways of opening apps.")
        .supportedFamilies([.systemLarge])
    }
}

struct ListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "list", provider: Provider()) { _ in
            ListView().containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Text list")
        .description("A plain list of apps.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct SpikeWidgets: WidgetBundle {
    var body: some Widget {
        MethodsWidget()
        ListWidget()
        UniversalWidget()
    }
}
