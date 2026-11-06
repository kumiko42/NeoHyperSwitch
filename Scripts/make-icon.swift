#!/usr/bin/env swift
import AppKit
import Foundation

// Original NeoHyperSwitch artwork. Run from the repository root:
// swift Scripts/make-icon.swift
// Draw each representation directly at its final pixel size, with a simpler 16/32 px face.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let build = root.appendingPathComponent("build")
let iconset = build.appendingPathComponent("NeoHyperSwitch.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

// Superelliptic corners join straight edges tangentially, with a softer transition
// than a circular rounded rectangle. The artwork occupies exactly 824 × 824.
func continuousSquare(_ rect: NSRect, radius: CGFloat) -> NSBezierPath {
    let path = NSBezierPath()
    let centers = [NSPoint(x: rect.maxX - radius, y: rect.maxY - radius),
                   NSPoint(x: rect.minX + radius, y: rect.maxY - radius),
                   NSPoint(x: rect.minX + radius, y: rect.minY + radius),
                   NSPoint(x: rect.maxX - radius, y: rect.minY + radius)]
    for corner in 0..<4 {
        for step in 0...48 {
            let angle = CGFloat(corner) * .pi / 2 + CGFloat(step) / 48 * .pi / 2
            let x = cos(angle), y = sin(angle)
            let point = NSPoint(x: centers[corner].x + radius * (x >= 0 ? 1 : -1) * pow(abs(x), 0.65),
                                y: centers[corner].y + radius * (y >= 0 ? 1 : -1) * pow(abs(y), 0.65))
            if corner == 0 && step == 0 { path.move(to: point) } else { path.line(to: point) }
        }
    }
    path.close()
    return path
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func gradient(_ colors: [NSColor], in path: NSBezierPath, angle: CGFloat) {
    NSGradient(colors: colors)!.draw(in: path, angle: angle)
}

func sideCard(x: CGFloat, angle: CGFloat, small: Bool) {
    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: x + 110, yBy: 510)
    transform.rotate(byDegrees: angle)
    transform.translateX(by: -110, yBy: -124)
    transform.concat()
    let bounds = NSRect(x: 0, y: 0, width: 220, height: 248)
    let path = rounded(bounds, 29)
    let shadow = NSShadow()
    shadow.shadowColor = color(0.02, 0.01, 0.12, 0.55)
    shadow.shadowBlurRadius = 25
    shadow.shadowOffset = NSSize(width: 0, height: -15)
    shadow.set()
    gradient([color(0.27, 0.30, 0.63), color(0.17, 0.13, 0.38)], in: path, angle: -70)
    NSShadow().set()
    color(0.68, 0.73, 1, 0.48).setStroke()
    path.lineWidth = small ? 9 : 4
    path.stroke()
    if !small {
        color(0.83, 0.86, 1, 0.22).setFill()
        rounded(NSRect(x: 20, y: 196, width: 180, height: 3), 1.5).fill()
        for i in 0..<3 {
            color(0.88, 0.88, 1, 0.6).setFill()
            NSBezierPath(ovalIn: NSRect(x: 24 + i * 18, y: 216, width: 7, height: 7)).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
}

func drawIcon(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(pixels) / 1024)
    transform.concat()
    let small = pixels <= 32
    let base = continuousSquare(NSRect(x: 100, y: 100, width: 824, height: 824), radius: 185)
    let shadow = NSShadow()
    shadow.shadowColor = color(0.04, 0.01, 0.13, 0.38)
    shadow.shadowBlurRadius = 32
    shadow.shadowOffset = NSSize(width: 0, height: -15)
    shadow.set()
    color(0.12, 0.09, 0.30).setFill()
    base.fill()
    NSShadow().set()
    gradient([color(0.08, 0.11, 0.31), color(0.23, 0.11, 0.46), color(0.45, 0.09, 0.47)], in: base, angle: -45)
    NSGraphicsContext.saveGraphicsState()
    base.addClip()
    NSGradient(starting: color(0.24, 0.47, 1, 0.5), ending: color(0.18, 0.32, 0.95, 0))!
        .draw(fromCenter: NSPoint(x: 250, y: 790), radius: 0,
              toCenter: NSPoint(x: 250, y: 790), radius: 660, options: [.drawsBeforeStartingLocation])
    NSGradient(starting: color(0.95, 0.16, 0.68, 0.35), ending: color(0.7, 0.12, 0.55, 0))!
        .draw(fromCenter: NSPoint(x: 820, y: 200), radius: 0,
              toCenter: NSPoint(x: 820, y: 200), radius: 560, options: [.drawsBeforeStartingLocation])
    let gloss = NSBezierPath()
    gloss.move(to: NSPoint(x: 70, y: 950))
    gloss.line(to: NSPoint(x: 960, y: 950))
    gloss.line(to: NSPoint(x: 960, y: 695))
    gloss.curve(to: NSPoint(x: 70, y: 730), controlPoint1: NSPoint(x: 650, y: 900), controlPoint2: NSPoint(x: 400, y: 610))
    gloss.close()
    gradient([color(1, 1, 1, 0), color(0.84, 0.91, 1, 0.15)], in: gloss, angle: 90)
    NSGraphicsContext.restoreGraphicsState()
    color(0.84, 0.85, 1, 0.18).setStroke()
    base.lineWidth = 2
    base.stroke()

    sideCard(x: 184, angle: 5, small: small)
    sideCard(x: 620, angle: -5, small: small)
    let front = NSRect(x: 316, y: 314, width: 392, height: 402)
    let rim = rounded(front, 44)
    let glow = NSShadow()
    glow.shadowColor = color(0.17, 0.64, 1, 0.35)
    glow.shadowBlurRadius = 32
    glow.shadowOffset = .zero
    glow.set()
    gradient([color(0.36, 0.94, 1), color(0.58, 0.65, 1), color(1, 0.43, 0.83)], in: rim, angle: -45)
    NSShadow().set()
    let inset: CGFloat = small ? 17 : 9
    let face = rounded(front.insetBy(dx: inset, dy: inset), 44 - inset)
    gradient([color(0.13, 0.27, 0.51), color(0.12, 0.12, 0.30), color(0.25, 0.13, 0.36)], in: face, angle: -65)
    NSGraphicsContext.saveGraphicsState()
    face.addClip()
    let titlebar = NSRect(x: front.minX, y: front.maxY - 78, width: front.width, height: 78)
    gradient([color(0.65, 0.83, 1, 0.13), color(1, 1, 1, 0.2)], in: NSBezierPath(rect: titlebar), angle: 90)
    color(0.80, 0.91, 1, 0.25).setFill()
    NSRect(x: front.minX, y: front.maxY - 79, width: front.width, height: small ? 9 : 2).fill()
    NSGraphicsContext.restoreGraphicsState()
    if !small {
        for (i, dotColor) in [color(0.69, 0.94, 1), color(0.77, 0.76, 1), color(1, 0.67, 0.87)].enumerated() {
            dotColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: front.minX + 32 + CGFloat(i) * 27, y: front.maxY - 48, width: 12, height: 12)).fill()
        }
        // Quiet content lines leave the luminous card silhouette dominant at small sizes.
        gradient([color(0.38, 0.84, 1, 0.8), color(0.77, 0.50, 1, 0.65)],
                 in: rounded(NSRect(x: 364, y: 524, width: 206, height: 14), 7), angle: 0)
        color(0.62, 0.70, 0.93, 0.24).setFill()
        rounded(NSRect(x: 364, y: 483, width: 290, height: 10), 5).fill()
        rounded(NSRect(x: 364, y: 450, width: 246, height: 10), 5).fill()
        for i in 0..<3 {
            color(0.79, 0.83, 1, i == 1 ? 0.9 : 0.28).setFill()
            rounded(NSRect(x: 466 + CGFloat(i) * 34, y: 244, width: 24, height: 7), 3.5).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes = [(16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"),
             (128, "128x128"), (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"),
             (512, "512x512"), (1024, "512x512@2x")]
for (pixels, name) in sizes {
    try drawIcon(pixels: pixels).write(to: iconset.appendingPathComponent("icon_\(name).png"))
}
try drawIcon(pixels: 1024).write(to: build.appendingPathComponent("icon_1024.png"))
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/NeoHyperSwitch.icns").path]
try process.run()
process.waitUntilExit()
if process.terminationStatus != 0 {
    // Some macOS 27 / restricted-session iconutil encoders reject valid iconsets.
    // Package native ICNS chunks directly; retain every representation.
    func bigEndian(_ value: Int) -> Data {
        var word = UInt32(value).bigEndian
        return withUnsafeBytes(of: &word) { Data($0) }
    }
    let types = ["", "ic11", "", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10"]
    var chunks = Data()
    func appendChunk(_ type: String, _ payload: Data) {
        chunks.append(Data(type.utf8))
        chunks.append(bigEndian(payload.count + 8))
        chunks.append(payload)
    }
    for ((pixels, name), type) in zip(sizes, types) {
        let png = try Data(contentsOf: iconset.appendingPathComponent("icon_\(name).png"))
        if name == "16x16" || name == "32x32" {
            // The native decoder expects legacy RGB + alpha for the two small 1× slots.
            let bitmap = NSBitmapImageRep(data: png)!
            var channels = [[UInt8](), [UInt8](), [UInt8]()]
            var alpha = Data()
            for y in 0..<pixels {
                for x in 0..<pixels {
                    // Legacy ICNS RGB is interpreted in Generic RGB by the native decoder.
                    let c = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.genericRGB)!
                    channels[0].append(UInt8((c.redComponent * 255).rounded()))
                    channels[1].append(UInt8((c.greenComponent * 255).rounded()))
                    channels[2].append(UInt8((c.blueComponent * 255).rounded()))
                    alpha.append(UInt8((c.alphaComponent * 255).rounded()))
                }
            }
            var rgb = Data()
            for channel in channels {
                // ICNS planar RLE: literal blocks contain 1…128 bytes.
                for start in stride(from: 0, to: channel.count, by: 128) {
                    let end = min(start + 128, channel.count)
                    rgb.append(UInt8(end - start - 1))
                    rgb.append(contentsOf: channel[start..<end])
                }
            }
            appendChunk(pixels == 16 ? "is32" : "il32", rgb)
            appendChunk(pixels == 16 ? "s8mk" : "l8mk", alpha)
        } else {
            appendChunk(type, png)
        }
    }
    var archive = Data("icns".utf8)
    archive.append(bigEndian(chunks.count + 8))
    archive.append(chunks)
    try archive.write(to: root.appendingPathComponent("Resources/NeoHyperSwitch.icns"))
    print("iconutil encoding unavailable; packed all ten native ICNS representations directly.")
}
print("Wrote Resources/NeoHyperSwitch.icns and build/NeoHyperSwitch.iconset")
