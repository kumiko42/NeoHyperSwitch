#!/usr/bin/env swift
import AppKit
import Foundation

// Original NeoHyperSwitch artwork. Run from the repository root:
// swift Scripts/make-icon.swift
// Each representation is drawn directly at its final pixel size, with a simpler 16/32 px face.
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

// Flat palette: one signal colour, ink and paper. No gradients.
let signal = color(1, 0.769, 0)
let ink = color(0.090, 0.094, 0.102)
let paper = color(0.984, 0.984, 0.976)

/// A window seen from the front: a rounded plate with three title-bar dots.
func window(_ rect: NSRect, fill: NSColor, dots: NSColor?) {
    fill.setFill()
    rounded(rect, 54).fill()
    guard let dots else { return }
    dots.setFill()
    for i in 0..<3 {
        NSBezierPath(ovalIn: NSRect(x: rect.minX + 46 + CGFloat(i) * 56, y: rect.maxY - 78, width: 36, height: 36)).fill()
    }
}

/// Two overlapping windows: the one you were in, and the one you switch to.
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
    // The dots would only blur at 16 and 32 px.
    let small = pixels <= 32

    let base = continuousSquare(NSRect(x: 100, y: 100, width: 824, height: 824), radius: 185)
    let shadow = NSShadow()
    shadow.shadowColor = color(0, 0, 0, 0.28)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    signal.setFill()
    base.fill()
    NSGraphicsContext.restoreGraphicsState()

    let size = NSSize(width: 452, height: 352)
    let back = NSRect(origin: NSPoint(x: 212, y: 450), size: size)
    let front = NSRect(origin: NSPoint(x: 360, y: 222), size: size)
    window(back, fill: ink, dots: small ? nil : signal)
    // A gap in the background colour separates the two windows.
    let gap: CGFloat = small ? 44 : 32
    signal.setFill()
    rounded(front.insetBy(dx: -gap, dy: -gap), 54 + gap).fill()
    window(front, fill: paper, dots: small ? nil : ink)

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
