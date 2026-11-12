import StasisKit
import SwiftUI

/// The iPhone as it will look, and the place to arrange it: drag icons to move them.
struct PhonePreview: View {
    @Environment(AppModel.self) private var model
    @Environment(AppInfoStore.self) private var infos
    @State private var page = 0

    private let width: CGFloat = 300
    private var height: CGFloat { width * 2.12 }
    private var iconSize: CGFloat { width * 0.165 }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: width * 0.17, style: .continuous)
                    .fill(.black)
                    .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
                screen
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.145, style: .continuous))
                    .padding(width * 0.035)
            }
            .frame(width: width, height: height)

            controls
        }
        .onAppear(perform: loadIcons)
        .onChange(of: model.config.apps) { loadIcons() }
    }

    @ViewBuilder private var screen: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.18, blue: 0.20), Color(red: 0.07, green: 0.08, blue: 0.09)],
                startPoint: .top, endPoint: .bottom)
            if let layout = model.layout {
                VStack(spacing: 0) {
                    statusBar
                    grid(layout)
                    Spacer(minLength: 0)
                    pageDots(count: layout.pages.count)
                    dock(layout.dock)
                }
            } else {
                Text("In “Remove these” mode, the home screen keeps your current arrangement, minus the removed apps.")
                    .font(.callout).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).padding(30)
            }
        }
    }

    private var statusBar: some View {
        HStack {
            Text("9:41").font(.system(size: 13, weight: .semibold))
            Spacer()
            Image(systemName: "battery.75percent").font(.system(size: 12))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 18)
    }

    /// Pages side by side in a paging scroll view, so a two-finger swipe flips pages like on the phone.
    private func grid(_ layout: ProfileBuilder.Layout) -> some View {
        let pages = layout.pages.isEmpty ? [[]] : layout.pages
        return ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(pages.indices, id: \.self) { index in
                    pageGrid(pages[index], index: index)
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.never)
        .scrollPosition(id: Binding(get: { min(page, pages.count - 1) }, set: { page = $0 ?? 0 }))
        .frame(maxHeight: .infinity)
    }

    private func pageGrid(_ icons: [ProfileBuilder.Icon], index: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 14) {
            ForEach(Array(icons.enumerated()), id: \.element) { position, icon in
                IconView(icon: icon, size: iconSize, showsLabel: true)
                    .dropDestination(for: String.self) { items, _ in
                        guard let app = items.first else { return false }
                        withAnimation(.snappy) { model.move(app, to: .page(index, position)) }
                        return true
                    }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            guard let app = items.first else { return false }
            withAnimation(.snappy) { model.move(app, to: .endOfPage(index)) }
            return true
        }
    }

    @ViewBuilder private func pageDots(count: Int) -> some View {
        if count > 1 {
            HStack(spacing: 7) {
                ForEach(0..<count, id: \.self) { i in
                    Circle().fill(.white.opacity(i == min(page, count - 1) ? 0.9 : 0.35)).frame(width: 6, height: 6)
                        .onTapGesture { withAnimation(.snappy) { page = i } }
                }
            }
            .padding(6)
            .background(.black.opacity(0.25), in: Capsule())
            .padding(.bottom, 10)
        }
    }

    private func dock(_ icons: [ProfileBuilder.Icon]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(icons.enumerated()), id: \.element) { position, icon in
                IconView(icon: icon, size: iconSize, showsLabel: false)
                    .frame(maxWidth: .infinity)
                    .dropDestination(for: String.self) { items, _ in
                        guard let app = items.first else { return false }
                        withAnimation(.snappy) { model.move(app, to: .dock(position)) }
                        return true
                    }
            }
        }
        .frame(height: iconSize + 22)
        .padding(.horizontal, 8)
        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
        .padding(.horizontal, 8).padding(.bottom, 10)
        .dropDestination(for: String.self) { items, _ in
            guard let app = items.first else { return false }
            withAnimation(.snappy) { model.move(app, to: .endOfDock) }
            return true
        }
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Toggle("Dock only", isOn: Binding(
                get: { model.config.homeScreen?.dockOnly ?? false },
                set: { on in withAnimation(.snappy) { model.setDockOnly(on); page = 0 } }))
                .toggleStyle(.switch).controlSize(.small)
                .disabled(model.config.mode == .remove)
            Text("Drag to set where icons start")
                .font(.caption).foregroundStyle(.secondary)
                .help("This is where icons start. The phone stays free to rearrange, add widgets, and tint icons. Changing it here sends it again.")
        }
    }

    private func loadIcons() {
        infos.load(ProfileBuilder.visibleApps(for: model.config) + model.config.apps)
    }
}

struct IconView: View {
    @Environment(AppInfoStore.self) private var infos
    let icon: ProfileBuilder.Icon
    let size: CGFloat
    let showsLabel: Bool

    var body: some View {
        VStack(spacing: 4) {
            switch icon {
            case .app(let id):
                AppIcon(bundleID: id, size: size).draggable(id) { AppIcon(bundleID: id, size: size) }
                if showsLabel { label(infos.name(id)) }
            case .folder(let name, let ids):
                folder(ids)
                if showsLabel { label(name) }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white).lineLimit(1)
            .frame(width: size + 14)
    }

    private func folder(_ ids: [String]) -> some View {
        let mini = size * 0.24
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(mini), spacing: size * 0.06), count: 3), spacing: size * 0.06) {
            ForEach(ids.prefix(9), id: \.self) { AppIcon(bundleID: $0, size: mini).draggable($0) }
        }
        .frame(width: size, height: size)
        .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

struct AppIcon: View {
    @Environment(AppInfoStore.self) private var infos
    let bundleID: String
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        Group {
            if let url = infos.icon(bundleID) {
                AsyncImage(url: url) { $0.resizable().interpolation(.high) } placeholder: { placeholder }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.62), Color(white: 0.42)], startPoint: .top, endPoint: .bottom)
            Image(systemName: bundleID == Catalog.settings ? "gearshape.fill" : "app.dashed")
                .font(.system(size: size * 0.5, weight: .regular))
                .foregroundStyle(.white.opacity(0.92))
        }
    }
}
