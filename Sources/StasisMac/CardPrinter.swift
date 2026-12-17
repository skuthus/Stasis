import AppKit
import PDFKit
import SwiftUI

/// The Stasis card: wallet size (85.6 × 54 mm), with the emergency code and how to use it.
/// Printed in black on white whatever the Mac's appearance.
struct StasisCard: View {
    let code: String
    let deviceName: String?
    var created: Date? = Date()

    private var metaLine: String? {
        var parts: [String] = []
        if let deviceName { parts.append("for \(deviceName)") }
        if let created { parts.append(created.formatted(date: .abbreviated, time: .omitted)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("STASIS").font(.system(size: 9, weight: .bold)).tracking(2.5)
                Spacer()
                Text("Emergency web access").font(.system(size: 7.5))
            }
            Spacer(minLength: 4)
            Text(code).font(.system(size: 17, weight: .semibold, design: .monospaced))
                .lineLimit(1).minimumScaleFactor(0.6)
            if let metaLine {
                Text(metaLine).font(.system(size: 7.5)).opacity(0.6).padding(.top, 2)
            }
            Spacer(minLength: 4)
            Text("On the iPhone: Settings › General › VPN & Device Management › Stasis · Web › Remove Profile, then enter this code.")
                .font(.system(size: 7)).fixedSize(horizontal: false, vertical: true)
            Text("The web stays open until you lock the phone again from your Mac, which makes a new code.")
                .font(.system(size: 6.5)).opacity(0.6).padding(.top, 3).fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(width: 242.6, height: 153)
        .foregroundStyle(.black)
        .background(.white)
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(Color.black.opacity(0.45), style: StrokeStyle(lineWidth: 0.5, dash: [3, 2])))
    }
}

/// A sheet showing the current Stasis emergency card, with Copy, iCloud Drive, and Print actions.
struct EmergencyCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let code: String
    let deviceName: String?
    let created: Date?
    @State private var copied = false
    @State private var savedTo: String?
    @State private var saveError: String?

    var body: some View {
        VStack(spacing: 18) {
            Text("Emergency web card").font(.title2.weight(.semibold))
            StasisCard(code: code, deviceName: deviceName, created: created)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
            Text("Keep this code somewhere apart from your iPhone. Locking again from this Mac replaces it with a new code.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(copied ? "Copied" : "Copy Code", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                }
                Button("Print Card…", systemImage: "printer") {
                    CardPrinter.print(code: code, deviceName: deviceName, created: created)
                }
                if let savedTo {
                    Label("Saved to \(savedTo)", systemImage: "checkmark.icloud").font(.caption).foregroundStyle(.secondary)
                } else {
                    Button("Save to iCloud Drive", systemImage: "icloud.and.arrow.up") { save() }
                        .disabled(!EmergencyCodeFile.iCloudAvailable)
                }
            }
            .controlSize(.small)
            if let saveError { Text(saveError).font(.caption).foregroundStyle(.red) }
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
        }
        .padding(28)
        .frame(width: 440)
    }

    private func save() {
        do {
            try EmergencyCodeFile.saveToICloud(code: code, deviceName: deviceName ?? "iPhone")
            savedTo = "iCloud Drive › Stasis"
            saveError = nil
        } catch {
            saveError = "Couldn’t save: \(error.localizedDescription)"
        }
    }
}

/// A full sheet of paper with the card in the corner and a line on what to do with it.
private struct CardPage: View {
    let card: StasisCard
    let size: CGSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            card
            Text("Cut along the dashed line and keep the card in your wallet or somewhere safe. Locking the phone again from your Mac makes a new code, so print a new card then.")
                .font(.system(size: 9)).foregroundStyle(Color.black.opacity(0.6))
                .frame(width: 300, alignment: .leading)
        }
        .padding(54)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(.white)
    }
}

@MainActor
enum CardPrinter {
    /// Renders the card as a one-page PDF (vector text) and opens the print panel, which can also save it as a PDF.
    static func print(code: String, deviceName: String?, created: Date? = Date()) {
        guard let info = NSPrintInfo.shared.copy() as? NSPrintInfo else { return }
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        guard let document = PDFDocument(data: pdf(code: code, deviceName: deviceName, created: created, paper: info.paperSize)),
              let operation = document.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false)
        else { return }
        operation.jobTitle = "Stasis Card"
        if let window = NSApp.keyWindow {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }

    static func pdf(code: String, deviceName: String?, created: Date? = Date(), paper size: CGSize) -> Data {
        let renderer = ImageRenderer(content: CardPage(card: StasisCard(code: code, deviceName: deviceName, created: created), size: size))
        renderer.proposedSize = ProposedViewSize(size)
        let data = NSMutableData()
        renderer.render { _, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let consumer = CGDataConsumer(data: data),
                  let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
        }
        return data as Data
    }
}
