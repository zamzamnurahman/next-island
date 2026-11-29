#!/usr/bin/env swift
// Draws NexIsland's app icon and writes Resources/AppIcon.icns.
//
// Usage: swift scripts/make-icon.swift
//
// An original design: a dark tile with the island — a pill hanging from the
// top edge — glowing in the default accent. Drawn in code so the icon is
// reproducible and lives in the repository as source, not as a binary.

import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext

    // macOS icon grid: the tile is inset ~10% with a ~22% corner radius.
    let inset = s * 0.098
    let tile = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    shadow.shadowBlurRadius = s * 0.03
    shadow.set()
    NSColor(calibratedWhite: 0.09, alpha: 1).setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()

    tilePath.addClip()
    NSGradient(colors: [
        NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.21, alpha: 1),
        NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.07, alpha: 1)
    ])!.draw(in: tile, angle: -90)

    // The island: a pill hanging from the top edge of the tile.
    let islandWidth = tile.width * 0.56
    let islandHeight = tile.width * 0.2
    let island = CGRect(
        x: tile.midX - islandWidth / 2,
        y: tile.maxY - islandHeight - tile.width * 0.16,
        width: islandWidth,
        height: islandHeight
    )
    let accent = NSColor(calibratedRed: 0.42, green: 0.73, blue: 1.0, alpha: 1)

    context.saveGState()
    context.setShadow(offset: .zero, blur: s * 0.09, color: accent.withAlphaComponent(0.55).cgColor)
    NSColor.black.setFill()
    NSBezierPath(roundedRect: island, xRadius: islandHeight / 2, yRadius: islandHeight / 2).fill()
    context.restoreGState()

    accent.withAlphaComponent(0.9).setStroke()
    let rim = NSBezierPath(roundedRect: island.insetBy(dx: s * 0.004, dy: s * 0.004), xRadius: islandHeight / 2, yRadius: islandHeight / 2)
    rim.lineWidth = max(1, s * 0.008)
    rim.stroke()

    // Inside the island: a dot and a short bar — "activity, at a glance".
    let dot = island.height * 0.34
    accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: island.minX + island.height * 0.36, y: island.midY - dot / 2, width: dot, height: dot)).fill()
    NSColor(calibratedWhite: 1, alpha: 0.85).setFill()
    let bar = CGRect(x: island.minX + island.height * 0.36 + dot * 1.6, y: island.midY - dot * 0.18,
                     width: island.width * 0.42, height: dot * 0.36)
    NSBezierPath(roundedRect: bar, xRadius: bar.height / 2, yRadius: bar.height / 2).fill()

    // Three rows below, the dashboard the island opens into.
    for row in 0..<3 {
        let width = tile.width * [0.5, 0.38, 0.44][row]
        let y = island.minY - tile.width * (0.14 + 0.1 * CGFloat(row))
        let line = CGRect(x: tile.midX - tile.width * 0.25, y: y, width: width, height: tile.width * 0.035)
        NSColor(calibratedWhite: 1, alpha: 0.18 - 0.04 * CGFloat(row)).setFill()
        NSBezierPath(roundedRect: line, xRadius: line.height / 2, yRadius: line.height / 2).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let output = root.appendingPathComponent("Resources/AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path)")
