#!/usr/bin/env swift
// Run from the repository root: swift Scripts/make-status-icon-preview.swift
import AppKit

let directory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
#if STATUS_ICON_PREVIEW
MainActor.assumeIsolated {
    for warning in [false, true] {
        for pixels in [18, 36, 64] {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            let transform = NSAffineTransform()
            transform.scale(by: CGFloat(pixels) / 18)
            transform.concat()
            StatusBarIcon.draw(warning: warning)
            NSGraphicsContext.restoreGraphicsState()
            let variant = warning ? "warning" : "normal"
            let size = pixels == 36 ? "18@2x" : (pixels == 18 ? "18@1x" : "64")
            try! rep.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("status-icon-\(variant)-\(size).png"))
        }
    }
}

// Review at an enlarged size, Retina menu-bar size, and native 1× size on both surfaces.
MainActor.assumeIsolated {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 432, pixelsHigh: 180,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                              isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    for (index, warning) in [false, true].enumerated() {
        for dark in [false, true] {
            let rect = NSRect(x: index * 216, y: dark ? 0 : 90, width: 216, height: 90)
            (dark ? NSColor(calibratedWhite: 0.12, alpha: 1) : NSColor.white).setFill()
            rect.fill()
            for (offset, size) in [(20.0, 64.0), (112.0, 36.0), (174.0, 18.0)] {
                NSGraphicsContext.saveGraphicsState()
                let transform = NSAffineTransform()
                transform.translateX(by: rect.minX + offset, yBy: rect.midY - size / 2)
                transform.scale(by: size / 18)
                transform.concat()
                let context = NSGraphicsContext.current!.cgContext
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                let variant = warning ? "warning" : "normal"
                let suffix = size == 36 ? "18@2x" : (size == 18 ? "18@1x" : "64")
                let rendered = NSImage(contentsOf: directory.appendingPathComponent("status-icon-\(variant)-\(suffix).png"))!
                rendered.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
                if dark {
                    context.setBlendMode(.sourceIn)
                    context.setFillColor(NSColor.white.cgColor)
                    context.fill(CGRect(x: 0, y: 0, width: 18, height: 18))
                }
                context.endTransparencyLayer()
                NSGraphicsContext.restoreGraphicsState()
            }
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("status-icon-contact-sheet.png"))
}

#else
// Interpret the app's exact drawing code together with this renderer, so the
// previews cannot drift away from the glyph that ships in the menu bar.
let source = try String(contentsOfFile: "Sources/NeoHyperSwitch/UI/StatusBarIcon.swift", encoding: .utf8)
let renderer = try String(contentsOfFile: #filePath, encoding: .utf8)
let script = directory.appendingPathComponent("status-icon-preview.swift")
try (source + "\n" + renderer.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)[1]).write(to: script, atomically: true, encoding: .utf8)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
process.arguments = ["-D", "STATUS_ICON_PREVIEW", script.path]
try process.run()
process.waitUntilExit()
exit(process.terminationStatus)
#endif
