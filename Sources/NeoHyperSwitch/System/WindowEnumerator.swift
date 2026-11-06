import AppKit
import CoreGraphics

/// What the switcher should list. Built from `AppSettings` once per open.
struct WindowQuery {
    var includeOffscreen = false
    var includeOtherScreens = true
    /// Quartz-coordinate frame of the screen the switcher opens on; used only
    /// when `includeOtherScreens` is false.
    var screenFrame: CGRect?
    /// Mission Control parity, see `AppSettings.includeAllWindows`.
    var includeAllWindows = false
    var excludedBundleIDs: Set<String> = []

    @MainActor
    static func fromSettings(screenFrame: CGRect?) -> WindowQuery {
        let settings = AppSettings.shared
        return WindowQuery(
            includeOffscreen: settings.includeOffscreenWindows,
            includeOtherScreens: settings.includeOtherScreens,
            screenFrame: screenFrame,
            includeAllWindows: settings.includeAllWindows,
            excludedBundleIDs: settings.excludedBundleIDs
        )
    }
}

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
        "com.apple.loginwindow",
        "com.apple.TextInputUI.xpc.CursorUIViewService",
        "com.apple.SafariPlatformSupport.Helper"
    ]

    /// `kCGNormalWindowLevel`, `kCGFloatingWindowLevel`, `kCGModalPanelWindowLevel`.
    private enum Layer {
        static let normal = 0
        static let floating = 3
        static let modalPanel = 8
    }

    static func snapshot(_ query: WindowQuery, appOrder: AppOrderTracker) -> [WindowInfo] {
        let t0 = ProcessInfo.processInfo.systemUptime
        let excluded = excludedSystemBundleIDs.union(query.excludedBundleIDs)
        // Asking CGWindowList for on-screen windows only is significantly
        // cheaper than walking the full ~400-window list on every open.
        let options: CGWindowListOption = query.includeOffscreen
            ? [.optionAll, .excludeDesktopElements]
            : [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawWindows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            Log.error("CGWindowListCopyWindowInfo returned no windows")
            return []
        }
        let t1 = ProcessInfo.processInfo.systemUptime

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownVisibleWindowNumbers: Set<Int> = query.includeAllWindows
            ? Set(NSApp.windows.filter { $0.isVisible && $0.level == .normal }.map(\.windowNumber))
            : []
        var applicationsByPID: [pid_t: NSRunningApplication] = [:]
        var bundleIDsByPID: [pid_t: String] = [:]
        var windows: [WindowInfo] = []
        windows.reserveCapacity(64)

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

            guard windowID > 0, alpha > 0.01 else { continue }
            guard bounds.width >= 60, bounds.height >= 40 else { continue }
            guard bounds.width < 12_000, bounds.height < 12_000 else { continue }
            guard layer == Layer.normal
                || (query.includeAllWindows && (layer == Layer.floating || layer == Layer.modalPanel))
            else { continue }
            if !query.includeOtherScreens, let screenFrame = query.screenFrame, !bounds.intersects(screenFrame) {
                continue
            }

            let isOnScreen = (raw[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
            if !query.includeOffscreen && !isOnScreen { continue }
            let title = raw[kCGWindowName as String] as? String ?? ""

            // Our own windows (Preferences, Setup) are listed only in "all
            // windows" mode and only while they are actually shown. The
            // switcher panel itself sits at pop-up-menu level and never
            // passes the layer check above.
            if ownerPID == ownPID {
                guard ownVisibleWindowNumbers.contains(Int(windowID)) else { continue }
            }

            guard let application = application(for: ownerPID), !application.isTerminated else { continue }
            let bundleID = application.bundleIdentifier
            if let bundleID, excluded.contains(bundleID) { continue }

            if layer != Layer.normal {
                // Floating and modal-panel levels are full of untitled HUDs and
                // overlays. Keep visible ones that look like real dialogs.
                guard isOnScreen else { continue }
                let looksLikeDialog = layer == Layer.modalPanel
                    && bounds.width >= 160 && bounds.height >= 100
                guard !title.isEmpty || looksLikeDialog else { continue }
            }

            switch application.activationPolicy {
            case .regular:
                break
            case .accessory:
                // Menu-bar apps keep hidden, untitled helper windows around
                // (often exactly 500×500). Off-screen, they are never useful.
                if !isOnScreen && title.isEmpty && ownerPID != ownPID { continue }
            case .prohibited:
                // Background agents and XPC services (for example the Open and
                // Save panel service) only in Mission Control mode, and only
                // when a sizeable window is actually on screen.
                guard query.includeAllWindows, isOnScreen,
                      bounds.width >= 160, bounds.height >= 100
                else { continue }
            @unknown default:
                continue
            }

            let ownerName = (raw[kCGWindowOwnerName as String] as? String)
                ?? application.localizedName
                ?? bundleID
                ?? "Application"
            let sharingState = (raw[kCGWindowSharingState as String] as? NSNumber)?.intValue ?? 1
            if let bundleID {
                bundleIDsByPID[ownerPID] = bundleID
            }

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

        let t2 = ProcessInfo.processInfo.systemUptime
        let result = order(
            windows,
            ownPID: ownPID,
            bundleIDsByPID: bundleIDsByPID,
            appOrder: appOrder
        )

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

    /// Groups windows by application in MRU order; inside an application,
    /// on-screen windows first, then CGWindowList's front-to-back order.
    private static func order(
        _ windows: [WindowInfo],
        ownPID: pid_t,
        bundleIDsByPID: [pid_t: String],
        appOrder: AppOrderTracker
    ) -> [WindowInfo] {
        let grouped = Dictionary(grouping: windows, by: \.pid)
        let workspaceFrontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // If this accessory app is itself frontmost (for example while the
        // Preferences window is open), fall back to the topmost window's owner.
        let frontmostPID: pid_t?
        if let workspaceFrontmostPID, workspaceFrontmostPID != ownPID {
            frontmostPID = workspaceFrontmostPID
        } else {
            frontmostPID = windows.first?.pid
        }
        let orderedPIDs = appOrder.orderedPIDs(
            frontmost: frontmostPID,
            running: uniqueWindowPIDs(in: windows),
            bundleIDs: bundleIDsByPID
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

        // Defensive: keep any window whose PID was somehow not ordered.
        if result.count != windows.count {
            let present = Set(result.map(\.id))
            result.append(contentsOf: windows.filter { !present.contains($0.id) })
        }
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
