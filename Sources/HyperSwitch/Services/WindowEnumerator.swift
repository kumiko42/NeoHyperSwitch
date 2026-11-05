import AppKit
import CoreGraphics

/// Fast, synchronous window snapshot.
///
/// We intentionally do not call Accessibility here: a hung application can
/// make AX calls take seconds, which is exactly what makes a switcher feel
/// stuck. AX is used only to resolve the chosen window at activation time.
@MainActor
enum WindowEnumerator {
    private static let excludedSystemBundleIDs: Set<String> = [
        "com.apple.dock",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.WindowManager",
        "com.apple.systemuiserver",
        "com.apple.wallpaper.agent",
        "com.apple.Spotlight",
        "com.apple.loginwindow"
    ]

    static func snapshot(
        includeOffscreen: Bool,
        includeOtherScreens: Bool = true,
        screenFrame: CGRect? = nil,
        excludedBundleIDs: Set<String>,
        appOrder: AppOrderTracker
    ) -> [WindowInfo] {
        let t0 = ProcessInfo.processInfo.systemUptime
        let excluded = excludedSystemBundleIDs.union(excludedBundleIDs)
        // Asking CGWindowList for on-screen windows only is significantly
        // cheaper than walking the full ~400-window list on every open.
        let options: CGWindowListOption = includeOffscreen
            ? [.optionAll, .excludeDesktopElements]
            : [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawWindows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            Log.error("CGWindowListCopyWindowInfo returned no windows")
            return []
        }
        let t1 = ProcessInfo.processInfo.systemUptime

        let ownPID = ProcessInfo.processInfo.processIdentifier
        var applicationsByPID: [pid_t: NSRunningApplication] = [:]
        var windows: [WindowInfo] = []
        windows.reserveCapacity(rawWindows.count)

        func application(for pid: pid_t) -> NSRunningApplication? {
            if let cached = applicationsByPID[pid] { return cached }
            guard let app = NSRunningApplication(processIdentifier: pid) else { return nil }
            applicationsByPID[pid] = app
            return app
        }

        for (index, raw) in rawWindows.enumerated() {
            guard
                let ownerPID = (raw[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                let windowID = (raw[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                let layer = (raw[kCGWindowLayer as String] as? NSNumber)?.intValue,
                let alpha = (raw[kCGWindowAlpha as String] as? NSNumber)?.doubleValue,
                let boundsDictionary = raw[kCGWindowBounds as String] as? [String: Any],
                let bounds = CGRect(dictionaryRepresentation: boundsDictionary as CFDictionary)
            else { continue }

            guard ownerPID != ownPID else { continue }
            guard layer == 0 else { continue }
            guard alpha > 0.01 else { continue }
            guard windowID > 0 else { continue }
            guard bounds.width >= 60, bounds.height >= 40 else { continue }
            guard bounds.width < 12_000, bounds.height < 12_000 else { continue }
            if !includeOtherScreens, let screenFrame, !bounds.intersects(screenFrame) {
                continue
            }

            guard let application = application(for: ownerPID) else { continue }
            guard !application.isTerminated else { continue }
            guard application.activationPolicy != .prohibited else { continue }

            let bundleID = application.bundleIdentifier
            if let bundleID, excluded.contains(bundleID) { continue }

            let isOnScreen = (raw[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
            if !includeOffscreen && !isOnScreen { continue }

            let title = raw[kCGWindowName as String] as? String ?? ""
            let ownerName = (raw[kCGWindowOwnerName as String] as? String)
                ?? application.localizedName
                ?? bundleID
                ?? "Application"
            let sharingState = (raw[kCGWindowSharingState as String] as? NSNumber)?.intValue ?? 1

            windows.append(
                WindowInfo(
                    id: windowID,
                    pid: ownerPID,
                    appName: ownerName,
                    bundleID: bundleID,
                    title: title,
                    frame: bounds,
                    isOnScreen: isOnScreen,
                    zIndex: index,
                    sharingState: sharingState
                )
            )
        }

        let grouped = Dictionary(grouping: windows, by: \.pid)
        let t2 = ProcessInfo.processInfo.systemUptime
        let workspaceFrontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // If this accessory app is itself frontmost (for example while
        // testing), fall back to the topmost normal window's owner.
        let frontmostPID: pid_t?
        if let workspaceFrontmostPID, workspaceFrontmostPID != ownPID {
            frontmostPID = workspaceFrontmostPID
        } else {
            frontmostPID = windows.first?.pid
        }
        let orderedPIDs = appOrder.orderedPIDs(
            frontmost: frontmostPID,
            running: uniqueWindowPIDs(in: windows)
        )

        var result: [WindowInfo] = []
        result.reserveCapacity(windows.count)
        for pid in orderedPIDs {
            guard var appWindows = grouped[pid], !appWindows.isEmpty else { continue }
            appWindows.sort { lhs, rhs in
                if lhs.isOnScreen != rhs.isOnScreen {
                    return lhs.isOnScreen && !rhs.isOnScreen
                }
                return lhs.zIndex < rhs.zIndex
            }
            result.append(contentsOf: appWindows)
        }

        // Defensive: if an app disappeared from NSWorkspace between the two
        // calls, its windows would not be in `orderedPIDs`. Keep them anyway.
        if result.count != windows.count {
            let present = Set(result.map(\.id))
            result.append(contentsOf: windows.filter { !present.contains($0.id) })
        }

        let t3 = ProcessInfo.processInfo.systemUptime
        func ms(_ start: TimeInterval, _ end: TimeInterval) -> Double { (end - start) * 1000 }
        Log.debug(String(
            format: "enumerate total=%.1fms list=%.1f loop=%.1f sort=%.1f raw=%d result=%d",
            ms(t0, t3),
            ms(t0, t1),
            ms(t1, t2),
            ms(t2, t3),
            rawWindows.count,
            result.count
        ))
        return result
    }

    private static func uniqueWindowPIDs(in windows: [WindowInfo]) -> [pid_t] {
        var seen = Set<pid_t>()
        var result: [pid_t] = []
        for window in windows where seen.insert(window.pid).inserted {
            result.append(window.pid)
        }
        return result
    }
}
