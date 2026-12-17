import StasisKit
import SwiftUI

/// The iPhone as it will look, and the place to arrange it: drag icons to move them.
struct PhonePreview: View {
    @Environment(AppModel.self) private var model
    @Environment(AppInfoStore.self) private var infos
    @State private var page = 0
    @State private var previewMode: PreviewMode = .home
    @State private var dropTarget: ProfileBuilder.Slot?

    private enum PreviewMode: String, CaseIterable, Identifiable {
        case home = "Home", lock = "Lock"
        var id: Self { self }
    }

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
        .onChange(of: model.config.web.level) { loadIcons() }
    }

    @ViewBuilder private var screen: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.18, blue: 0.20), Color(red: 0.07, green: 0.08, blue: 0.09)],
                startPoint: .top, endPoint: .bottom)
            if previewMode == .lock {
                lockScreen
            } else if let layout = model.layout {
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

    private var lockScreen: some View {
        VStack(spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.top, 24)
            Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .padding(.top, 12)
            Text("9:41")
                .font(.system(size: 64, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.95))
                .padding(.top, -4)
            Spacer()
            Group {
                if let line = model.config.touches.lockScreenFootnote, !line.isEmpty {
                    Text(line)
                        .foregroundStyle(.white.opacity(0.85))
                } else {
                    Text("Lock screen line appears here")
                        .foregroundStyle(.white.opacity(0.32))
                        .italic()
                }
            }
            .font(.system(size: 11, weight: .medium))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            Capsule()
                .fill(.white.opacity(0.5))
                .frame(width: 96, height: 4)
                .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        let isPageTargeted = dropTarget == .endOfPage(index)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 14) {
            ForEach(Array(icons.enumerated()), id: \.element) { position, icon in
                let slot = ProfileBuilder.Slot.page(index, position)
                let targeted = dropTarget == slot
                IconView(icon: icon, size: iconSize, showsLabel: true, isDropTarget: targeted)
                    .dropDestination(for: String.self) { items, _ in
                        dropTarget = nil
                        guard let app = items.first else { return false }
                        withAnimation(.snappy) { model.move(app, to: slot) }
                        return true
                    } isTargeted: { isOver in
                        withAnimation(.easeInOut(duration: 0.12)) {
                            if isOver { dropTarget = slot } else if dropTarget == slot { dropTarget = nil }
                        }
                    }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(isPageTargeted ? 0.65 : 0), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                .padding(.horizontal, 8)
        )
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            dropTarget = nil
            guard let app = items.first else { return false }
            withAnimation(.snappy) { model.move(app, to: .endOfPage(index)) }
            return true
        } isTargeted: { isOver in
            withAnimation(.easeInOut(duration: 0.12)) {
                let slot = ProfileBuilder.Slot.endOfPage(index)
                if isOver { dropTarget = slot } else if dropTarget == slot { dropTarget = nil }
            }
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
        let isDockTargeted = dropTarget == .endOfDock
        return HStack(spacing: 0) {
            ForEach(Array(icons.enumerated()), id: \.element) { position, icon in
                let slot = ProfileBuilder.Slot.dock(position)
                let targeted = dropTarget == slot
                IconView(icon: icon, size: iconSize, showsLabel: false, isDropTarget: targeted)
                    .frame(maxWidth: .infinity)
                    .dropDestination(for: String.self) { items, _ in
                        dropTarget = nil
                        guard let app = items.first else { return false }
                        withAnimation(.snappy) { model.move(app, to: slot) }
                        return true
                    } isTargeted: { isOver in
                        withAnimation(.easeInOut(duration: 0.12)) {
                            if isOver { dropTarget = slot } else if dropTarget == slot { dropTarget = nil }
                        }
                    }
            }
        }
        .frame(height: iconSize + 22)
        .padding(.horizontal, 8)
        .background(.white.opacity(isDockTargeted ? 0.28 : 0.18), in: RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(isDockTargeted ? 0.85 : 0), lineWidth: 2)
        )
        .padding(.horizontal, 8).padding(.bottom, 10)
        .dropDestination(for: String.self) { items, _ in
            dropTarget = nil
            guard let app = items.first else { return false }
            withAnimation(.snappy) { model.move(app, to: .endOfDock) }
            return true
        } isTargeted: { isOver in
            withAnimation(.easeInOut(duration: 0.12)) {
                if isOver { dropTarget = .endOfDock } else if dropTarget == .endOfDock { dropTarget = nil }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Picker("Preview", selection: $previewMode) {
                    ForEach(PreviewMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small)
                .frame(width: 112)

                if previewMode == .home {
                    Toggle("Dock only", isOn: Binding(
                        get: { model.config.homeScreen?.dockOnly ?? false },
                        set: { on in withAnimation(.snappy) { model.setDockOnly(on); page = 0 } }))
                        .toggleStyle(.switch).controlSize(.small)
                        .disabled(model.config.mode == .remove)
                }
            }
            Text(previewMode == .home ? "Drag to set where icons start" : "Set the lock screen line in Touches")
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
    var isDropTarget = false

    var body: some View {
        VStack(spacing: 4) {
            switch icon {
            case .app(let id):
                AppIcon(bundleID: id, size: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: isDropTarget ? 2.5 : 0)
                    )
                    .scaleEffect(isDropTarget ? 1.08 : 1)
                    .draggable(id) { AppIcon(bundleID: id, size: size) }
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
        let style = Self.fallbackStyle(for: bundleID)
        return ZStack {
            LinearGradient(colors: [style.top, style.bottom], startPoint: .top, endPoint: .bottom)
            Image(systemName: style.symbol)
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(style.foreground)
        }
    }

    private struct IconStyle {
        let symbol: String
        let top: Color
        let bottom: Color
        var foreground: Color = .white
    }

    /// Recognizable color-matched SF Symbol icons for built-in Apple apps that aren't on the App Store lookup API.
    private static func fallbackStyle(for bundleID: String) -> IconStyle {
        switch bundleID {
        case Catalog.phone:
            IconStyle(symbol: "phone.fill", top: Color(red: 0.34, green: 0.87, blue: 0.42), bottom: Color(red: 0.16, green: 0.72, blue: 0.27))
        case Catalog.messages:
            IconStyle(symbol: "message.fill", top: Color(red: 0.34, green: 0.87, blue: 0.42), bottom: Color(red: 0.16, green: 0.72, blue: 0.27))
        case Catalog.facetime:
            IconStyle(symbol: "video.fill", top: Color(red: 0.34, green: 0.87, blue: 0.42), bottom: Color(red: 0.16, green: 0.72, blue: 0.27))
        case "com.apple.mobiletimer":
            IconStyle(symbol: "clock.fill", top: Color(white: 0.18), bottom: Color(white: 0.08))
        case "com.apple.camera":
            IconStyle(symbol: "camera.fill", top: Color(white: 0.82), bottom: Color(white: 0.56), foreground: Color(white: 0.14))
        case "com.apple.mobileslideshow":
            IconStyle(symbol: "photo.fill", top: Color(red: 0.98, green: 0.98, blue: 0.99), bottom: Color(red: 0.88, green: 0.90, blue: 0.94), foreground: Color(red: 0.95, green: 0.42, blue: 0.32))
        case "com.apple.Maps":
            IconStyle(symbol: "map.fill", top: Color(red: 0.28, green: 0.78, blue: 0.55), bottom: Color(red: 0.15, green: 0.56, blue: 0.85))
        case "com.apple.mobilecal":
            IconStyle(symbol: "calendar", top: Color(white: 0.98), bottom: Color(white: 0.90), foreground: Color(red: 0.90, green: 0.24, blue: 0.22))
        case "com.apple.mobilenotes":
            IconStyle(symbol: "note.text", top: Color(red: 0.99, green: 0.82, blue: 0.25), bottom: Color(red: 0.94, green: 0.68, blue: 0.12))
        case "com.apple.reminders":
            IconStyle(symbol: "list.bullet", top: Color(white: 0.98), bottom: Color(white: 0.90), foreground: Color(red: 0.18, green: 0.52, blue: 0.96))
        case "com.apple.weather":
            IconStyle(symbol: "cloud.sun.fill", top: Color(red: 0.26, green: 0.62, blue: 0.96), bottom: Color(red: 0.12, green: 0.36, blue: 0.78))
        case "com.apple.calculator":
            IconStyle(symbol: "plus.forwardslash.minus", top: Color(white: 0.24), bottom: Color(white: 0.11), foreground: Color(red: 1.0, green: 0.62, blue: 0.12))
        case "com.apple.Music":
            IconStyle(symbol: "music.note", top: Color(red: 0.98, green: 0.34, blue: 0.42), bottom: Color(red: 0.86, green: 0.14, blue: 0.28))
        case "com.apple.podcasts":
            IconStyle(symbol: "antenna.radiowaves.left.and.right", top: Color(red: 0.66, green: 0.30, blue: 0.96), bottom: Color(red: 0.45, green: 0.15, blue: 0.78))
        case "com.apple.Passbook":
            IconStyle(symbol: "wallet.pass.fill", top: Color(white: 0.22), bottom: Color(white: 0.08))
        case "com.apple.Passwords":
            IconStyle(symbol: "key.fill", top: Color(white: 0.95), bottom: Color(white: 0.85), foreground: Color(red: 0.20, green: 0.55, blue: 0.92))
        case "com.apple.findmy":
            IconStyle(symbol: "location.circle.fill", top: Color(red: 0.25, green: 0.82, blue: 0.44), bottom: Color(red: 0.10, green: 0.62, blue: 0.32))
        case "com.apple.mobilemail":
            IconStyle(symbol: "envelope.fill", top: Color(red: 0.22, green: 0.62, blue: 0.98), bottom: Color(red: 0.10, green: 0.42, blue: 0.88))
        case "com.apple.DocumentsApp":
            IconStyle(symbol: "folder.fill", top: Color(white: 0.97), bottom: Color(white: 0.88), foreground: Color(red: 0.18, green: 0.55, blue: 0.96))
        case "com.apple.MobileAddressBook":
            IconStyle(symbol: "person.crop.circle.fill", top: Color(red: 0.76, green: 0.70, blue: 0.64), bottom: Color(red: 0.54, green: 0.48, blue: 0.42))
        case "com.apple.VoiceMemos":
            IconStyle(symbol: "waveform", top: Color(white: 0.16), bottom: Color(white: 0.06), foreground: Color(red: 0.96, green: 0.24, blue: 0.22))
        case "com.apple.compass":
            IconStyle(symbol: "safari", top: Color(white: 0.18), bottom: Color(white: 0.08))
        case "com.apple.Health":
            IconStyle(symbol: "heart.fill", top: Color(white: 0.99), bottom: Color(white: 0.92), foreground: Color(red: 0.98, green: 0.20, blue: 0.36))
        case "com.apple.Fitness":
            IconStyle(symbol: "figure.run.circle.fill", top: Color(white: 0.14), bottom: Color(white: 0.05), foreground: Color(red: 0.68, green: 0.96, blue: 0.22))
        case "com.apple.Bridge":
            IconStyle(symbol: "applewatch", top: Color(white: 0.18), bottom: Color(white: 0.07))
        case "com.apple.Home":
            IconStyle(symbol: "house.fill", top: Color(white: 0.98), bottom: Color(white: 0.90), foreground: Color(red: 0.98, green: 0.64, blue: 0.12))
        case "com.apple.iBooks":
            IconStyle(symbol: "book.fill", top: Color(red: 1.0, green: 0.64, blue: 0.18), bottom: Color(red: 0.94, green: 0.44, blue: 0.08))
        case "com.apple.news":
            IconStyle(symbol: "newspaper.fill", top: Color(red: 0.98, green: 0.26, blue: 0.38), bottom: Color(red: 0.84, green: 0.12, blue: 0.26))
        case "com.apple.stocks":
            IconStyle(symbol: "chart.line.uptrend.xyaxis", top: Color(white: 0.20), bottom: Color(white: 0.08), foreground: Color(red: 0.30, green: 0.68, blue: 0.98))
        case "com.apple.tv":
            IconStyle(symbol: "tv.fill", top: Color(white: 0.20), bottom: Color(white: 0.07))
        case "com.apple.Magnifier":
            IconStyle(symbol: "magnifyingglass", top: Color(white: 0.24), bottom: Color(white: 0.10))
        case "com.apple.measure":
            IconStyle(symbol: "ruler.fill", top: Color(white: 0.22), bottom: Color(white: 0.09), foreground: Color(red: 0.98, green: 0.82, blue: 0.22))
        case "com.apple.shortcuts":
            IconStyle(symbol: "square.stack.3d.up.fill", top: Color(red: 0.20, green: 0.26, blue: 0.48), bottom: Color(red: 0.12, green: 0.14, blue: 0.30), foreground: Color(red: 0.96, green: 0.42, blue: 0.56))
        case Catalog.safari:
            IconStyle(symbol: "safari.fill", top: Color(red: 0.22, green: 0.72, blue: 0.98), bottom: Color(red: 0.08, green: 0.46, blue: 0.94))
        case Catalog.appStore:
            IconStyle(symbol: "apple.logo", top: Color(red: 0.18, green: 0.62, blue: 0.98), bottom: Color(red: 0.06, green: 0.42, blue: 0.88))
        case Catalog.settings:
            IconStyle(symbol: "gearshape.fill", top: Color(white: 0.66), bottom: Color(white: 0.44))
        default:
            IconStyle(symbol: "app.dashed", top: Color(white: 0.62), bottom: Color(white: 0.42), foreground: .white.opacity(0.92))
        }
    }
}
