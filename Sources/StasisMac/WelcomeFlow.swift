import StasisKit
import SwiftUI

/// First launch: what Stasis is, what you need, Apple's helper, and a starting point. Nothing touches the phone.
struct WelcomeFlow: View {
    @Environment(AppModel.self) private var model
    @State private var page: Page = .hello

    enum Page: Int, CaseIterable {
        case hello, how, helper, choose
        var title: String { ["Welcome to Stasis", "How it works", "Install Apple’s helper", "Choose a starting point"][rawValue] }
    }

    var body: some View {
        WalkthroughFrame(
            progress: (page.rawValue + 1, Page.allCases.count), title: page.title,
            back: page == .hello ? nil : { page = Page(rawValue: page.rawValue - 1)! },
            cancelTitle: "Skip", cancel: finish
        ) {
            switch page {
            case .hello: hello
            case .how: how
            case .helper: ConfiguratorSetup()
            case .choose: choose
            }
        } primary: {
            if page == .choose {
                Button("Start") { finish() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else {
                Button(page == .helper && !model.toolsInstalled ? "Do This Later" : "Continue") {
                    page = Page(rawValue: page.rawValue + 1)!
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var hello: some View {
        Group {
            Text("Stasis makes your iPhone a calm one: only the apps you choose, and as much or as little of the web as you like. You set it up here on your Mac, and it stays that way until you change it here.")
                .font(.title3).fixedSize(horizontal: false, vertical: true)
            Text("What you’ll need").font(.headline).padding(.top, 6)
            need("laptopcomputer", "This Mac")
            need("iphone", "Your iPhone and its charging cable")
            need("wifi", "Wi-Fi, and your Apple Account password")
            need("clock", "About 45 minutes")
            Callout(.info, "Setting up **erases your iPhone** so it starts empty, with only what you choose. Your photos, messages, and contacts come back from iCloud when you sign in. Stasis helps you check that nothing you need is left behind first.")
        }
    }

    private func need(_ symbol: String, _ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(.tint).frame(width: 24) }
    }

    private var how: some View {
        Group {
            phase(1, "Choose what stays",
                  "Pick your apps and how much web the iPhone can reach, here on your Mac. Nothing happens to the phone yet.")
            phase(2, "Set up the iPhone",
                  "Plug it in and click **Set Up iPhone…**. Stasis walks you through saving what matters, erasing it, linking it to this Mac, and adding your apps.")
            phase(3, "Lock it",
                  "Your choices go onto the iPhone, and you get an emergency card in case you ever need the web.")
            Callout(.info, "Nothing is permanent. Plug the iPhone in any time to change things, take a break, or remove Stasis completely.")
        }
    }

    private func phase(_ number: Int, _ title: String, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.title3.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(Circle().fill(.tint))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var choose: some View {
        Group {
            Text("Pick the one closest to what you want. You can change every app and setting afterwards.")
                .foregroundStyle(.secondary)
            ForEach((try? Bundles.all()) ?? [], id: \.id) { entry in
                Button { withAnimation(.snappy) { model.useBundle(entry.config) } } label: {
                    BundleCard(name: entry.config.name, blurb: StartSection.blurbs[entry.id] ?? "",
                               isCurrent: entry.config.name == model.config.name)
                }
                .buttonStyle(.plain)
            }
            Text("When you click **Start**, the main window shows a preview of your iPhone. Change anything you like, then plug the iPhone in and click **Set Up iPhone…** at the bottom.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func finish() { model.showWelcome = false }
}
