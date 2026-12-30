import ApplicationServices
import CoreGraphics
import Foundation

/// Reports when the active application moves focus between its own windows.
///
/// macOS only announces *application* switches. Clicking from one Chrome
/// window to another is visible through Accessibility alone, so this observes
/// the frontmost application, one at a time.
///
/// All calls into the observed application happen on a private queue with a
/// short timeout: if it hangs, only focus tracking is delayed.
final class FocusedWindowObserver: @unchecked Sendable {
    struct Report: Sendable {
        let pid: pid_t
        /// nil if the application did not name a regular window.
        let windowID: CGWindowID?
        /// System uptime at which the window had focus.
        let time: TimeInterval
    }

    /// The application is being observed from now on. The report names the
    /// window that has focus already.
    var onAttached: (@MainActor @Sendable (Report) -> Void)?
    var onFocusChanged: (@MainActor @Sendable (Report) -> Void)?

    /// In order of preference; only the first supported one is used. The main
    /// window can change while a panel keeps the keyboard focus.
    private static let notifications = [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification]
    private static let timeout: Float = 0.25
    /// Applications that are still launching do not answer yet.
    private static let retryDelays: [TimeInterval] = [0.5, 1, 2]

    private let queue = DispatchQueue(
        label: "io.github.kumiko42.neohyperswitch.focus-observer",
        qos: .userInitiated
    )
    private let lock = NSLock()
    /// The application to observe; guarded by `lock` so that queued work for
    /// an application the user already left can be skipped.
    private var wantedPID: pid_t = 0
    /// Confined to `queue`.
    private var attached: (pid: pid_t, observer: AXObserver)?

    /// Observes `pid` instead of the current application; nil observes none.
    func observe(pid: pid_t?) {
        lock.withLock { wantedPID = pid ?? 0 }
        queue.async { [self] in
            guard let pid else { return detach() }
            attach(pid: pid, attempt: 0)
        }
    }

    private func isWanted(_ pid: pid_t) -> Bool {
        lock.withLock { wantedPID == pid }
    }

    private func attach(pid: pid_t, attempt: Int) {
        guard isWanted(pid) else { return }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, Self.timeout)
        if attached?.pid == pid { return reportAttached(pid, application) }
        detach()

        var created: AXObserver?
        guard AXObserverCreate(pid, focusObserverCallback, &created) == .success, let observer = created else {
            return retry(pid: pid, attempt: attempt)
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let isObserving = Self.notifications.contains {
            AXObserverAddNotification(observer, application, $0 as CFString, context) == .success
        }
        guard isObserving else {
            return retry(pid: pid, attempt: attempt)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        attached = (pid, observer)
        reportAttached(pid, application)
    }

    private func retry(pid: pid_t, attempt: Int) {
        guard AXIsProcessTrusted(), attempt < Self.retryDelays.count else {
            Log.debug("Cannot observe focus of application \(pid); using the window stack instead")
            return
        }
        queue.asyncAfter(deadline: .now() + Self.retryDelays[attempt]) { [self] in
            attach(pid: pid, attempt: attempt + 1)
        }
    }

    private func detach() {
        guard let attached else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(attached.observer), .commonModes)
        self.attached = nil
    }

    /// Asking after the observer is in place leaves no gap: a later change
    /// is reported as an event.
    private func reportAttached(_ pid: pid_t, _ application: AXUIElement) {
        let time = ProcessInfo.processInfo.systemUptime
        let window: AXUIElement? = AXWindow.attribute(kAXFocusedWindowAttribute, of: application)
        let report = Report(pid: pid, windowID: window.flatMap(regularWindowID), time: time)
        DispatchQueue.main.async { [onAttached] in
            MainActor.assumeIsolated { onAttached?(report) }
        }
    }

    /// Called on the main run loop; hands over to `queue` immediately.
    fileprivate func focusDidChange(to element: AXUIElement) {
        let time = ProcessInfo.processInfo.systemUptime
        queue.async { [self] in
            var pid: pid_t = 0
            guard AXUIElementGetPid(element, &pid) == .success,
                  let windowID = regularWindowID(element)
            else { return }
            let report = Report(pid: pid, windowID: windowID, time: time)
            DispatchQueue.main.async { [onFocusChanged] in
                MainActor.assumeIsolated { onFocusChanged?(report) }
            }
        }
    }

    /// Sheets and popovers belong to the window they are attached to.
    private func regularWindowID(_ element: AXUIElement) -> CGWindowID? {
        AXUIElementSetMessagingTimeout(element, Self.timeout)
        guard AXWindow.attribute(kAXRoleAttribute, of: element) == kAXWindowRole else { return nil }
        return AXWindow.windowID(of: element)
    }
}

private func focusObserverCallback(
    _: AXObserver,
    element: AXUIElement,
    _: CFString,
    context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    Unmanaged<FocusedWindowObserver>.fromOpaque(context).takeUnretainedValue().focusDidChange(to: element)
}
