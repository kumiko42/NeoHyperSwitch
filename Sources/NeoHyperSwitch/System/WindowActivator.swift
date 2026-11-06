import AppKit
import ApplicationServices
import CoreGraphics

/// Resolves a CGWindowID to an Accessibility window and raises it.
///
/// The public Accessibility API has no stable window-number attribute, so we
/// use the long-standing `_AXUIElementGetWindow` symbol when available. If it
/// is missing (or the app does not expose it), we fall back to matching the
/// title and frame. If everything fails we still activate the owning app, so a
/// selected card never turns into a no-op.
///
/// AX calls run on a dedicated serial queue: a hung target application must
/// never be able to freeze the event tap or the status-bar UI thread.
enum WindowActivator {
    private static let queue = DispatchQueue(
        label: "io.github.kumiko42.neohyperswitch.window-activator",
        qos: .userInitiated
    )

    private typealias AXGetWindowFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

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
        guard let application = NSRunningApplication(processIdentifier: window.pid), !application.isTerminated else {
            Log.error("Cannot activate window \(window.id): application \(window.pid) is gone")
            return
        }

        if application.isHidden {
            application.unhide()
        }

        let axApplication = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(axApplication, 0.25)

        let axWindow = findAccessibilityWindow(for: window, in: axApplication)

        if let axWindow {
            AXUIElementSetMessagingTimeout(axWindow, 0.25)
            // Un-minimize before raising. Without this, kAXRaiseAction on a
            // minimized window is a no-op in several apps.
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

        let activated = application.activate(options: [.activateAllWindows])
        if !activated {
            Log.error("NSRunningApplication.activate failed for \(window.appName) (\(window.pid))")
        }

        AXUIElementSetAttributeValue(
            axApplication,
            kAXFrontmostAttribute as CFString,
            kCFBooleanTrue
        )

        if let axWindow {
            let raiseResult = AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
            if raiseResult != .success {
                Log.error("kAXRaiseAction failed for window \(window.id): \(raiseResult.rawValue)")
            }
            // Setting the app's kAXFocusedWindow attribute is unsupported by
            // many apps. Set the window's own main/focused attributes instead.
            AXUIElementSetAttributeValue(axWindow, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(axWindow, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        } else {
            Log.info("No AX window match for \(window.id) (\(window.appName)); activated app only")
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
