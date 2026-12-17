#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Renders the Stasis macOS app icon (the S-padlock mark in a macOS squircle) to Assets/AppIcon.icns.
let root = URL(filePath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let assetsDir = root.appending(path: "Assets", directoryHint: .isDirectory)
let iconset = FileManager.default.temporaryDirectory.appending(path: "Stasis-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

func renderIcon(size px: Int) -> Data {
    let s = CGFloat(px)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Scale from 1024-unit design space.
    ctx.scaleBy(x: s / 1024.0, y: s / 1024.0)

    // macOS icon grid: 824×824 squircle centered in 1024×1024 with subtle drop shadow.
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 185.4
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: CGColor(gray: 0, alpha: 0.42))
    ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.10, alpha: 1))
    ctx.addPath(tilePath)
    ctx.fillPath()
    ctx.restoreGState()

    // Background obsidian gradient inside the tile.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let bgColors = [
        CGColor(red: 0.145, green: 0.155, blue: 0.175, alpha: 1),
        CGColor(red: 0.055, green: 0.060, blue: 0.070, alpha: 1),
    ] as CFArray
    let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0, 1])!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: 512, y: 924),
        end: CGPoint(x: 512, y: 100),
        options: [])

    // Subtle inner rim highlight.
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.10))
    ctx.setLineWidth(3)
    ctx.addPath(CGPath(
        roundedRect: tileRect.insetBy(dx: 1.5, dy: 1.5),
        cornerWidth: cornerRadius - 1.5, cornerHeight: cornerRadius - 1.5, transform: nil))
    ctx.strokePath()

    // S-padlock mark (matching Stasis Launcher's emblem).
    let cx: CGFloat = 512
    let cy: CGFloat = 512
    let strokeW: CGFloat = 68
    let arcRadius: CGFloat = 122   // centerline radius (outer = 156, inner = 88)
    let topCenterY: CGFloat = cy + 124
    let botCenterY: CGFloat = cy - 124
    let gap: CGFloat = 42          // clean separation between open ends and middle bar
    let barHalfH: CGFloat = 54
    let barHalfW: CGFloat = 172

    let markColor = CGColor(red: 0.955, green: 0.955, blue: 0.945, alpha: 1)

    // Subtle soft shadow behind the unified mark using a transparency layer.
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: CGColor(gray: 0, alpha: 0.45))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)

    // Top arch: connected on the left into the middle bar, open on the right above the bar.
    let topPath = CGMutablePath()
    topPath.move(to: CGPoint(x: cx - arcRadius, y: cy))
    topPath.addLine(to: CGPoint(x: cx - arcRadius, y: topCenterY))
    topPath.addArc(center: CGPoint(x: cx, y: topCenterY), radius: arcRadius, startAngle: .pi, endAngle: 0, clockwise: true)
    topPath.addLine(to: CGPoint(x: cx + arcRadius, y: cy + barHalfH + gap))

    // Bottom arch: connected on the right from the middle bar, open on the left below the bar.
    let botPath = CGMutablePath()
    botPath.move(to: CGPoint(x: cx + arcRadius, y: cy))
    botPath.addLine(to: CGPoint(x: cx + arcRadius, y: botCenterY))
    botPath.addArc(center: CGPoint(x: cx, y: botCenterY), radius: arcRadius, startAngle: 0, endAngle: .pi, clockwise: true)
    botPath.addLine(to: CGPoint(x: cx - arcRadius, y: cy - barHalfH - gap))

    ctx.setStrokeColor(markColor)
    ctx.setLineWidth(strokeW)
    ctx.setLineCap(.butt)
    ctx.addPath(topPath)
    ctx.addPath(botPath)
    ctx.strokePath()

    // Middle lock bar with a single continuous keyhole path (no self-overlap).
    let barRect = CGRect(x: cx - barHalfW, y: cy - barHalfH, width: barHalfW * 2, height: barHalfH * 2)
    let barAndKeyhole = CGMutablePath()
    barAndKeyhole.addRoundedRect(in: barRect, cornerWidth: 26, cornerHeight: 26)

    // Continuous keyhole outline: circle arc joining smoothly into the tapered stem.
    let khCircleR: CGFloat = 19
    let khCircleY: CGFloat = cy + 12
    let joinAngle: CGFloat = asin(9.5 / khCircleR) // where stem meets circle bottom
    let keyhole = CGMutablePath()
    keyhole.addArc(
        center: CGPoint(x: cx, y: khCircleY), radius: khCircleR,
        startAngle: -.pi / 2 + joinAngle, endAngle: 3 * .pi / 2 - joinAngle, clockwise: false)
    keyhole.addLine(to: CGPoint(x: cx - 14.5, y: cy - 30))
    keyhole.addLine(to: CGPoint(x: cx + 14.5, y: cy - 30))
    keyhole.closeSubpath()
    barAndKeyhole.addPath(keyhole)

    ctx.setFillColor(markColor)
    ctx.addPath(barAndKeyhole)
    ctx.fillPath(using: .evenOdd)

    ctx.endTransparencyLayer()

    ctx.restoreGState()

    let image = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: image)
    return rep.representation(using: .png, properties: [:])!
}

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in entries {
    try renderIcon(size: px).write(to: iconset.appending(path: name))
}

let icnsURL = assetsDir.appending(path: "AppIcon.icns")
let process = Process()
process.executableURL = URL(filePath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(1)
}
// Also write a preview PNG to /tmp or print path if requested.
if CommandLine.arguments.contains("--preview") {
    let preview = assetsDir.appending(path: "AppIcon-preview.png")
    try renderIcon(size: 512).write(to: preview)
    print("Wrote \(preview.path)")
}
print("Wrote \(icnsURL.path)")
