#!/usr/bin/env swift
import AppKit
import Foundation

// Draws a simple, original HyperSwitch icon. Run from the repository root:
//   swift Scripts/make-icon.swift
// The generated Resources/NeoHyperSwitch.icns is copied into the app by build.sh.

let outputDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let buildDirectory = outputDirectory.appendingPathComponent("build", isDirectory: true)
try? FileManager.default.createDirectory(at: buildDirectory, withIntermediateDirectories: true)

let canvas = NSSize(width: 1024, height: 1024)
let image = NSImage(size: canvas)
image.lockFocus()

let bounds = NSRect(origin: .zero, size: canvas)
let backgroundPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 38, dy: 38), xRadius: 220, yRadius: 220)
let gradient = NSGradient(
    colors: [
        NSColor(calibratedRed: 0.13, green: 0.34, blue: 0.92, alpha: 1),
        NSColor(calibratedRed: 0.35, green: 0.62, blue: 1.00, alpha: 1)
    ]
)!
gradient.draw(in: backgroundPath, angle: -55)

// Back window.
let backRect = NSRect(x: 220, y: 360, width: 470, height: 350)
let backPath = NSBezierPath(roundedRect: backRect, xRadius: 34, yRadius: 34)
NSColor(calibratedWhite: 1, alpha: 0.30).setFill()
backPath.fill()
NSColor(calibratedWhite: 1, alpha: 0.55).setStroke()
backPath.lineWidth = 10
backPath.stroke()

let backTitle = NSBezierPath()
backTitle.move(to: NSPoint(x: backRect.minX + 8, y: backRect.maxY - 74))
backTitle.line(to: NSPoint(x: backRect.maxX - 8, y: backRect.maxY - 74))
NSColor(calibratedWhite: 1, alpha: 0.35).setStroke()
backTitle.lineWidth = 8
backTitle.stroke()

// Front window.
let frontRect = NSRect(x: 390, y: 250, width: 470, height: 350)
let frontPath = NSBezierPath(roundedRect: frontRect, xRadius: 34, yRadius: 34)
NSColor(calibratedWhite: 0.08, alpha: 0.92).setFill()
frontPath.fill()
NSColor.white.setStroke()
frontPath.lineWidth = 12
frontPath.stroke()

let frontTitle = NSBezierPath()
frontTitle.move(to: NSPoint(x: frontRect.minX + 8, y: frontRect.maxY - 74))
frontTitle.line(to: NSPoint(x: frontRect.maxX - 8, y: frontRect.maxY - 74))
NSColor(calibratedWhite: 1, alpha: 0.55).setStroke()
frontTitle.lineWidth = 8
frontTitle.stroke()

for (index, color) in [
    NSColor(calibratedRed: 1, green: 0.38, blue: 0.36, alpha: 1),
    NSColor(calibratedRed: 1, green: 0.78, blue: 0.24, alpha: 1),
    NSColor(calibratedRed: 0.32, green: 0.82, blue: 0.42, alpha: 1)
].enumerated() {
    let dot = NSRect(
        x: frontRect.minX + 38 + CGFloat(index) * 34,
        y: frontRect.maxY - 44,
        width: 18,
        height: 18
    )
    color.setFill()
    NSBezierPath(ovalIn: dot).fill()
}

let chevron = NSBezierPath()
chevron.move(to: NSPoint(x: frontRect.minX + 150, y: frontRect.minY + 112))
chevron.line(to: NSPoint(x: frontRect.minX + 190, y: frontRect.minY + 152))
chevron.line(to: NSPoint(x: frontRect.minX + 150, y: frontRect.minY + 192))
chevron.lineWidth = 18
chevron.lineCapStyle = .round
chevron.lineJoinStyle = .round
NSColor(calibratedWhite: 1, alpha: 0.85).setStroke()
chevron.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not render icon")
}

let sourceURL = buildDirectory.appendingPathComponent("icon_source.png")
try png.write(to: sourceURL)

// NSImage renders at 2x on this machine, and sips' ICNS writer wants a
// 1024x1024 sRGB source. Normalize before converting.
let normalizedURL = buildDirectory.appendingPathComponent("icon_1024.png")
let resample = Process()
resample.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
resample.arguments = [
    "-z", "1024", "1024",
    "-m", "/System/Library/ColorSync/Profiles/sRGB Profile.icc",
    sourceURL.path,
    "--out", normalizedURL.path
]
try resample.run()
resample.waitUntilExit()

let outputURL = outputDirectory.appendingPathComponent("Resources/NeoHyperSwitch.icns")
let convert = Process()
convert.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
convert.arguments = ["-s", "format", "icns", normalizedURL.path, "--out", outputURL.path]
try convert.run()
convert.waitUntilExit()

if FileManager.default.fileExists(atPath: outputURL.path) {
    print("Wrote \(outputURL.path)")
} else {
    print("Failed to write Resources/NeoHyperSwitch.icns")
    exit(1)
}
