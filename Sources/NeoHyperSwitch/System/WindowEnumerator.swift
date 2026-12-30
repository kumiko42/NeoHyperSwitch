import AppKit
import CoreGraphics

/// What the switcher should list. Built from `AppSettings` once per open.
struct WindowQuery {
    var scope = WindowFilter.Scope()
    var ordering = WindowOrdering.Options()

    /// `screenFrame` is the Quartz-coordinate frame of the screen the
    /// switcher opens on.
    @MainActor
    static func fromSettings(screenFrame: CGRect?, frontmostAppOnly: Bool = false) -> WindowQuery {
        let settings = AppSettings.shared
        return WindowQuery(
            scope: WindowFilter.Scope(
                includeMinimized: settings.includeMinimizedWindows,
                includeOffscreen: settings.includeOffscreenWindows,
                includeAllWindows: settings.includeAllWindows,
                hideOverlays: settings.hideOverlayWindows,
                excludedBundleIDs: settings.excludedBundleIDs
            ),
            ordering: WindowOrdering.Options(
                mode: settings.windowSortMode,
                screenFrame: settings.includeOtherScreens ? nil : screenFrame,
                frontmostAppOnly: frontmostAppOnly
            )
        )
    }
}

/// Fast, synchronous window snapshot: list, filter, order.
///
/// We intentionally do not call Accessibility here: a hung application can
/// make AX calls take seconds, which is exactly what makes a switcher feel
/// stuck. AX is used only in the background, to follow focus changes and to
/// resolve the chosen window at activation time.
@MainActor
enum WindowEnumerator {
    static func snapshot(_ query: WindowQuery, focusTracker: FocusTracker) -> WindowSnapshot {
        let start = ProcessInfo.processInfo.systemUptime
        let serverWindows = WindowServer.windows(
            onScreenOnly: !query.scope.includeMinimized && !query.scope.includeOffscreen
        )
        let listed = ProcessInfo.processInfo.systemUptime

        var filter = WindowFilter(scope: query.scope, for: serverWindows)
        let windows = serverWindows.enumerated().compactMap { index, window in
            filter.windowInfo(for: window, zIndex: index)
        }
        let filtered = ProcessInfo.processInfo.systemUptime

        let snapshot = WindowOrdering.arrange(
            windows,
            context: focusTracker.orderingContext(),
            options: query.ordering
        )
        let end = ProcessInfo.processInfo.systemUptime
        Log.debug(String(
            format: "enumerate total=%.1fms list=%.1f filter=%.1f sort=%.1f raw=%d result=%d",
            (end - start) * 1000,
            (listed - start) * 1000,
            (filtered - listed) * 1000,
            (end - filtered) * 1000,
            serverWindows.count,
            snapshot.windows.count
        ))
        return snapshot
    }
}
