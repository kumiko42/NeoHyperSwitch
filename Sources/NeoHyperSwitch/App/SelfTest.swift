import AppKit
import ApplicationServices

/// A headless diagnostic mode used by the build/test workflow:
///   open -n dist/NeoHyperSwitch.app --args --self-test
/// It writes a report and a sample thumbnail to ~/Library/Logs/NeoHyperSwitch/.
@MainActor
enum SelfTest {
    static func run(
        thumbnailService: ThumbnailService,
        appOrder: AppOrderTracker,
        tapStarted: Bool
    ) {
        var lines: [String] = []
        lines.append("NeoHyperSwitch self-test")
        lines.append("date: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("bundle: \(Bundle.main.bundlePath)")
        lines.append("permissions: \(Permissions.snapshotDescription())")
        lines.append("event tap started: \(tapStarted)")
        lines.append("SkyLight fast activation available: \(SkyLight.isAvailable)")

        let windows = WindowEnumerator.snapshot(
            WindowQuery(includeOffscreen: true, includeAllWindows: AppSettings.shared.includeAllWindows),
            appOrder: appOrder
        )
        lines.append("switchable windows: \(windows.count)")
        for window in windows.prefix(40) {
            lines.append(
                "  id=\(window.id) pid=\(window.pid) app=\(window.appName) "
                + "title=\(window.title) onScreen=\(window.isOnScreen) "
                + "frame=\(Int(window.frame.origin.x)),\(Int(window.frame.origin.y)) "
                + "\(Int(window.frame.width))x\(Int(window.frame.height))"
            )
        }

        if let frontmost = NSWorkspace.shared.frontmostApplication {
            let axApp = AXUIElementCreateApplication(frontmost.processIdentifier)
            AXUIElementSetMessagingTimeout(axApp, 0.5)
            var value: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value)
            let axWindows = value as? [AXUIElement] ?? []
            lines.append(
                "frontmost=\(frontmost.localizedName ?? "?") pid=\(frontmost.processIdentifier) "
                + "axResult=\(result.rawValue) axWindows=\(axWindows.count)"
            )
        }

        let captureTargets = Array(windows.filter(\.isOnScreen).prefix(8))
        thumbnailService.setMaxPixelWidth(960)
        if !captureTargets.isEmpty {
            thumbnailService.prepare(windows: captureTargets)
        }

        write(lines: lines, targets: captureTargets, thumbnailService: thumbnailService, attempt: 0)
    }

    private static func write(
        lines: [String],
        targets: [WindowInfo],
        thumbnailService: ThumbnailService,
        attempt: Int
    ) {
        // Give ScreenCaptureKit time to deliver its first frames. Re-check a
        // few times instead of relying on one arbitrary delay.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            var captured = 0
            for target in targets where thumbnailService.cachedImage(for: target.id) != nil {
                captured += 1
            }

            if captured == 0 && attempt < 2 && Permissions.screenRecording {
                write(
                    lines: lines,
                    targets: targets,
                    thumbnailService: thumbnailService,
                    attempt: attempt + 1
                )
                return
            }

            var report = lines
            report.append("thumbnails captured: \(captured)/\(targets.count)")

            if let first = targets.first, let image = thumbnailService.cachedImage(for: first.id) {
                let bitmap = NSBitmapImageRep(cgImage: image)
                if let data = bitmap.representation(using: .png, properties: [:]) {
                    let url = logDirectory.appendingPathComponent("self-test-thumbnail.png")
                    try? data.write(to: url)
                    report.append("thumbnail sample: \(url.path) (\(image.width)x\(image.height))")
                }
            }

            let text = report.joined(separator: "\n")
            let url = logDirectory.appendingPathComponent("self-test.log")
            try? text.write(to: url, atomically: true, encoding: .utf8)
            FileHandle.standardOutput.write((text + "\n").data(using: .utf8) ?? Data())
            Log.info("Self-test finished; report at \(url.path)")
            NSApp.terminate(nil)
        }
    }

    static var logDirectory: URL {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        let directory = base.appendingPathComponent("Logs/NeoHyperSwitch", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
