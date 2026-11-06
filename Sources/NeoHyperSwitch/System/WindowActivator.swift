import AppKit
import ApplicationServices
import CoreGraphics

/// Brings the selected window to the front as quickly as possible.
///
/// Order of operations, chosen for perceived speed:
///  1. Off-screen (minimized / other Space) windows are un-minimized through
///     Accessibility first, because nothing can front a minimized window.
///  2. `SkyLight.focus` fronts the exact window and makes it key in a single
///     WindowServer transaction. This is what the user sees.
///  3. An Accessibility raise follows on the same queue to keep the app's own
///     notion of main/focused window consistent. It no longer blocks the
///     visual switch.
/// If SkyLight is unavailable, the public `NSRunningApplication.activate` +
/// AX raise path is used instead.
///
/// AX calls run on a dedicated serial queue with short messaging timeouts: a
/// hung target application must never freeze the event tap or the UI.
enum WindowActivator {
    private static let queue = DispatchQueue(
        label: "io.github.kumiko42.neohyperswitch.window-activator",
        qos: .userInteractive
    )

    private typealias AXGetWindowFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    /// Long-standing private AX call that maps an AX window to its CGWindowID.
    private static let getWindowFunction: AXGetWindowFunction? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else {
            return nil
        }
        return unsafeBitCast(symbol, to: AXGetWindowFunction.self)
    }()

    static func activate(_ window: WindowInfo) {
        queue.async {
            activateSync(window)
        }
    }

    private static func activateSync(_ window: WindowInfo) {
        let startedAt = ProcessInfo.processInfo.systemUptime
        guard let application = NSRunningApplication(processIdentifier: window.pid), !application.isTerminated else {
            Log.error("Cannot activate window \(window.id): application \(window.pid) is gone")
            return
        }

        if application.isHidden {
            application.unhide()
        }

        let axApplication = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(axApplication, 0.25)

        var axWindow: AXUIElement?
        if !window.isOnScreen {
            axWindow = findAccessibilityWindow(for: window, in: axApplication)
            if let axWindow {
                unminimizeIfNeeded(axWindow)
            }
        }

        let fastPath = SkyLight.focus(windowID: window.id, pid: window.pid)
        let afterFront = ProcessInfo.processInfo.systemUptime
        if !fastPath {
            if !application.activate(options: []) {
                Log.error("NSRunningApplication.activate failed for \(window.appName) (\(window.pid))")
            }
            AXUIElementSetAttributeValue(
                axApplication,
                kAXFrontmostAttribute as CFString,
                kCFBooleanTrue
            )
        }

        if axWindow == nil {
            axWindow = findAccessibilityWindow(for: window, in: axApplication)
        }
        if let axWindow {
            AXUIElementSetMessagingTimeout(axWindow, 0.25)
            let raiseResult = AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
            if raiseResult != .success, !fastPath {
                Log.error("kAXRaiseAction failed for window \(window.id): \(raiseResult.rawValue)")
            }
            // Setting the app's kAXFocusedWindow attribute is unsupported by
            // many apps. Set the window's own main/focused attributes instead.
            AXUIElementSetAttributeValue(axWindow, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(axWindow, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        } else if !fastPath {
            Log.info("No AX window match for \(window.id) (\(window.appName)); activated app only")
        }

        let finishedAt = ProcessInfo.processInfo.systemUptime
        Log.info(String(
            format: "Activated window %u via %@ in %.1fms (front %.1fms)",
            window.id,
            fastPath ? "SkyLight" : "NSRunningApplication",
            (finishedAt - startedAt) * 1000,
            (afterFront - startedAt) * 1000
        ))
    }

    private static func unminimizeIfNeeded(_ axWindow: AXUIElement) {
        AXUIElementSetMessagingTimeout(axWindow, 0.25)
        // kAXRaiseAction on a minimized window is a no-op in many apps.
        var minimizedValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            axWindow,
            kAXMinimizedAttribute as CFString,
            &minimizedValue
        ) == .success,
           let minimized = minimizedValue as? Bool,
           minimized {
            AXUIElementSetAttributeValue(
                axWindow,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
        }
    }

    private static func findAccessibilityWindow(
        for window: WindowInfo,
        in axApplication: AXUIElement
    ) -> AXUIElement? {
        guard let axWindows: [AXUIElement] = copyAttribute(axApplication, kAXWindowsAttribute) else {
            return nil
        }

        if let getWindowFunction {
            for axWindow in axWindows {
                AXUIElementSetMessagingTimeout(axWindow, 0.2)
                var windowID: CGWindowID = 0
                if getWindowFunction(axWindow, &windowID) == .success, windowID == window.id {
                    return axWindow
                }
            }
        }

        // Fallback matching is intentionally conservative. Title-only matching
        // can select the wrong window in apps with several identically titled
        // windows, so require both the title and the frame to agree.
        for axWindow in axWindows {
            AXUIElementSetMessagingTimeout(axWindow, 0.2)
            let title: String = copyAttribute(axWindow, kAXTitleAttribute) ?? ""
            guard let frame = axFrame(of: axWindow) else { continue }
            let titlesMatch = title == window.title || (title.isEmpty && window.title.isEmpty)
            if titlesMatch && framesAreClose(frame, window.frame) {
                return axWindow
            }
        }

        return nil
    }

    private static func copyAttribute<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard result == .success, let value else { return nil }
        return value as? T
    }

    private static func axFrame(of window: AXUIElement) -> CGRect? {
        guard
            let position = axPoint(of: window, attribute: kAXPositionAttribute),
            let size = axSize(of: window)
        else { return nil }
        return CGRect(origin: position, size: size)
    }

    private static func axPoint(of element: AXUIElement, attribute: String) -> CGPoint? {
        guard let value: AXValue = copyAttribute(element, attribute) else { return nil }
        guard AXValueGetType(value) == .cgPoint else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(value, .cgPoint, &point) else { return nil }
        return point
    }

    private static func axSize(of element: AXUIElement) -> CGSize? {
        guard let value: AXValue = copyAttribute(element, kAXSizeAttribute) else { return nil }
        guard AXValueGetType(value) == .cgSize else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(value, .cgSize, &size) else { return nil }
        return size
    }

    private static func framesAreClose(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        let tolerance: CGFloat = 24
        return abs(lhs.origin.x - rhs.origin.x) <= tolerance
            && abs(lhs.origin.y - rhs.origin.y) <= tolerance
            && abs(lhs.size.width - rhs.size.width) <= tolerance
            && abs(lhs.size.height - rhs.size.height) <= tolerance
    }
}
