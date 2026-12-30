import AppKit
import CoreGraphics

/// Decides which WindowServer windows are worth switching to.
///
/// Create one per window list: it looks up what the list does not tell about
/// those windows, and which of our own were visible at that moment.
@MainActor
struct WindowFilter {
    /// Which kinds of windows the user wants to see.
    struct Scope {
        var includeMinimized = false
        /// Windows on other Spaces and of hidden applications.
        var includeOffscreen = false
        /// Mission Control parity, see `AppSettings.includeAllWindows`.
        var includeAllWindows = false
        /// Leave out click-through overlays.
        var hideOverlays = false
        var excludedBundleIDs: Set<String> = []
        /// Also accept off-screen windows for which there is no reason, such
        /// as one that is just about to appear.
        var includeUnexplained = false
    }

    private static let systemBundleIDs: Set<String> = [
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
        static let switchable: Set<Int> = [normal, floating, modalPanel]
    }

    private let scope: Scope
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private let ownWindowNumbers: Set<Int>
    /// nil if the system does not tell.
    private let flags: [CGWindowID: WindowFlags]?
    /// The Spaces shown now, where an open window would be on screen. nil if
    /// that does not hold: Stage Manager puts open windows aside.
    private let visibleSpaces: Set<UInt64>?
    /// Processes that are not applications but own windows, often many.
    private var otherPIDs: Set<pid_t> = []

    init(scope: Scope, for windows: [ServerWindow]) {
        self.scope = scope
        flags = SkyLight.windowFlags(of: windows.filter { Layer.switchable.contains($0.layer) }.map(\.id))
        visibleSpaces = scope.includeOffscreen && !scope.includeUnexplained && !Self.usesStageManager
            ? SkyLight.visibleSpaces()
            : nil
        ownWindowNumbers = scope.includeAllWindows
            ? Set(NSApp.windows.filter { $0.isVisible && $0.level == .normal }.map(\.windowNumber))
            : []
    }

    /// Describes `window` for the switcher, or returns nil if it should not
    /// be listed. `zIndex` is its position in the front-to-back list.
    mutating func windowInfo(for window: ServerWindow, zIndex: Int) -> WindowInfo? {
        guard hasSwitchableShape(window) else { return nil }

        // Our own windows (Preferences, Setup) are listed only in "all
        // windows" mode and only while they are actually shown. The switcher
        // panel itself sits at pop-up-menu level and never passes the layer
        // check.
        if window.pid == ownPID, !ownWindowNumbers.contains(Int(window.id)) { return nil }

        guard let application = application(for: window.pid) else { return nil }
        let bundleID = application.bundleIdentifier
        if let bundleID,
           Self.systemBundleIDs.contains(bundleID) || scope.excludedBundleIDs.contains(bundleID) {
            return nil
        }
        guard isAllowed(window, policy: application.activationPolicy), isOpenSomewhere(window) else { return nil }

        return WindowInfo(
            id: window.id,
            pid: window.pid,
            appName: window.ownerName ?? application.localizedName ?? bundleID ?? "Application",
            bundleID: bundleID,
            title: window.title,
            frame: window.bounds,
            isOnScreen: window.isOnScreen,
            isMinimized: isMinimized(window),
            isFloating: window.layer != Layer.normal || isOverlay(window),
            zIndex: zIndex,
            sharingState: window.sharingState
        )
    }

    /// Checks that need nothing but the window itself.
    private func hasSwitchableShape(_ window: ServerWindow) -> Bool {
        let size = window.bounds.size
        guard window.alpha > 0.01,
              size.width >= 60, size.height >= 40,
              size.width < 12_000, size.height < 12_000,
              isInScope(window)
        else { return false }

        switch window.layer {
        case Layer.normal:
            return true
        case Layer.floating, Layer.modalPanel:
            // Floating and modal-panel levels are full of untitled HUDs and
            // overlays. Keep visible ones that look like real dialogs.
            guard scope.includeAllWindows, window.isOnScreen else { return false }
            return !window.title.isEmpty
                || (window.layer == Layer.modalPanel && isSizeable(window))
        default:
            return false
        }
    }

    private func isInScope(_ window: ServerWindow) -> Bool {
        if window.isOnScreen { return !(scope.hideOverlays && isOverlay(window)) }
        // Without flags the two kinds look the same; either option shows both.
        guard flags != nil else { return scope.includeMinimized || scope.includeOffscreen }
        return isMinimized(window) ? scope.includeMinimized : scope.includeOffscreen
    }

    /// Applications keep many windows around that are closed or were never
    /// shown. An off-screen window is worth listing only if it is minimized,
    /// hidden together with its application, or on another Space.
    private func isOpenSomewhere(_ window: ServerWindow) -> Bool {
        if window.isOnScreen || scope.includeUnexplained || isMinimized(window) { return true }
        guard let flags = flags?[window.id], !flags.contains(.hiddenWithApp),
              let spaces = SkyLight.spaces(of: window.id)
        else { return true }
        return !spaces.isEmpty && (visibleSpaces.map(spaces.isDisjoint) ?? true)
    }

    private static var usesStageManager: Bool {
        UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "GloballyEnabled") == true
    }

    private func isMinimized(_ window: ServerWindow) -> Bool {
        !window.isOnScreen && flags?[window.id]?.contains(.minimized) == true
    }

    private func isOverlay(_ window: ServerWindow) -> Bool {
        flags?[window.id]?.contains(.clickThrough) == true
    }

    private func isAllowed(_ window: ServerWindow, policy: NSApplication.ActivationPolicy) -> Bool {
        switch policy {
        case .regular:
            return true
        case .accessory:
            // Menu-bar apps keep hidden, untitled helper windows around
            // (often exactly 500×500). Off-screen, they are never useful.
            return window.isOnScreen || isMinimized(window) || !window.title.isEmpty || window.pid == ownPID
        case .prohibited:
            // Background agents and XPC services (for example the Open and
            // Save panel service) only in Mission Control mode, and only when
            // a sizeable window is actually on screen.
            return scope.includeAllWindows && window.isOnScreen && isSizeable(window)
        @unknown default:
            return false
        }
    }

    private func isSizeable(_ window: ServerWindow) -> Bool {
        window.bounds.width >= 160 && window.bounds.height >= 100
    }

    private mutating func application(for pid: pid_t) -> NSRunningApplication? {
        guard !otherPIDs.contains(pid) else { return nil }
        let application = RunningApplications.application(for: pid)
        if application == nil { otherPIDs.insert(pid) }
        return application
    }
}
