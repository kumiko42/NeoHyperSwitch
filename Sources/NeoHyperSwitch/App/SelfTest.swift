import AppKit
import ApplicationServices

/// A headless diagnostic mode used by the build/test workflow:
///   open -n dist/NeoHyperSwitch.app --args --self-test
/// It writes a report and a sample thumbnail to ~/Library/Logs/NeoHyperSwitch/.
@MainActor
enum SelfTest {
    static func run(
        thumbnailService: ThumbnailService,
        focusTracker: FocusTracker,
        tapStarted: Bool
    ) {
        var lines: [String] = []
        lines.append("NeoHyperSwitch self-test")
        lines.append("date: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("bundle: \(Bundle.main.bundlePath)")
        lines.append("permissions: \(Permissions.snapshotDescription())")
        lines.append("event tap started: \(tapStarted)")
        lines.append("SkyLight fast activation available: \(SkyLight.isAvailable)")

        let settings = AppSettings.shared
        let snapshot = WindowEnumerator.snapshot(
            WindowQuery(
                scope: WindowFilter.Scope(
                    includeMinimized: true, includeOffscreen: true, includeAllWindows: settings.includeAllWindows
                ),
                ordering: WindowOrdering.Options(mode: settings.windowSortMode)
            ),
            focusTracker: focusTracker
        )
        let windows = snapshot.windows
        lines.append("window order: \(settings.windowSortMode)")
        lines.append("current window: \(snapshot.currentID ?? 0), quick ⌘Tab goes to: \(snapshot.previousID ?? 0)")
        lines.append(snapshotTiming(focusTracker: focusTracker))
        lines.append("switchable windows: \(windows.count)")
        for window in windows.prefix(40) {
            lines.append(
                "  id=\(window.id) pid=\(window.pid) app=\(window.appName) "
                + "title=\(window.title) onScreen=\(window.isOnScreen) minimized=\(window.isMinimized) "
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

    /// Taps ⌘Tab a few times, slowly and then quickly, and checks that the
    /// taps toggle between the two most recently used windows:
    ///   open -n dist/NeoHyperSwitch.app --args --switch-test
    /// This really moves focus; it ends on the window it started from.
    static func runSwitchTest(switcher: SwitcherController) {
        var visited: [CGWindowID] = []
        func tap() {
            switcher.handleCmdTab(backwards: false, currentApp: false)
            switcher.handleCommandReleased()
        }
        func note() { visited.append(windowInFront() ?? 0) }

        // Two slow taps, observed one by one, then two within 150 ms.
        let steps: [(TimeInterval, () -> Void)] = [
            (1.0, note), (1.1, tap), (2.3, note), (2.4, tap), (3.6, note),
            (3.7, tap), (3.85, tap), (5.0, note)
        ]
        for (delay, step) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                MainActor.assumeIsolated(step)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.2) {
            let toggles = visited.count == 4 && visited[1] != visited[0]
                && visited[2] == visited[0] && visited[3] == visited[0]
            let text = "switch test (\(AppSettings.shared.windowSortMode.title)): "
                + "\(toggles ? "passed" : "FAILED"), windows in front: \(visited)"
            try? text.write(
                to: logDirectory.appendingPathComponent("switch-test.log"), atomically: true, encoding: .utf8
            )
            Log.info(text)
            NSApp.terminate(nil)
        }
    }

    /// What the system shows, independent of our own focus tracking.
    private static func windowInFront() -> CGWindowID? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        return WindowServer.windows(onScreenOnly: true).first { $0.pid == pid && $0.layer == 0 }?.id
    }

    /// How long the synchronous part of opening the switcher takes.
    private static func snapshotTiming(focusTracker: FocusTracker) -> String {
        let query = WindowQuery.fromSettings(screenFrame: ScreenLocator.switcherScreen().map(ScreenLocator.quartzFrame))
        let samples = (0..<50).map { _ -> Double in
            let start = ProcessInfo.processInfo.systemUptime
            _ = WindowEnumerator.snapshot(query, focusTracker: focusTracker)
            return (ProcessInfo.processInfo.systemUptime - start) * 1000
        }
        let sorted = samples.sorted()
        return String(
            format: "window snapshot: first %.2fms, median %.2fms, slowest %.2fms",
            samples[0], sorted[sorted.count / 2], sorted[sorted.count - 1]
        )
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
