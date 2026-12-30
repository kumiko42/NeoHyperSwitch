import AppKit

/// Follows which window the user works in, so the switcher can list windows
/// in the order they were last used.
///
/// Three sources feed `FocusHistory`:
///  1. our own switches, known exactly and immediately;
///  2. application activations from NSWorkspace, where the topmost window of
///     the application is taken as the focused one;
///  3. focus changes inside the active application, from Accessibility.
/// None of this runs while the switcher opens; it only reads the result.
@MainActor
final class FocusTracker {
    private let settings = AppSettings.shared
    private let observer = FocusedWindowObserver()
    private var history = FocusHistory()
    private var activationObserver: NSObjectProtocol?
    /// The application whose in-app focus changes are being reported.
    private var observedPID: pid_t?
    /// The user may have moved to another window.
    var onFocusChange: (() -> Void)?
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func start() {
        guard activationObserver == nil else { return }
        observer.onAttached = { [weak self] report in self?.observerDidAttach(report) }
        observer.onFocusChanged = { [weak self] report in self?.focusDidChange(report) }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return }
            let pid = application.processIdentifier
            let bundleID = application.bundleIdentifier
            MainActor.assumeIsolated {
                self?.applicationDidActivate(pid: pid, bundleID: bundleID)
            }
        }
        seed()
    }

    /// Forgets what was used when and starts over from the window stack.
    func reset() {
        settings.clearAppOrder()
        seed()
    }

    private func seed() {
        // Floating panels and system alerts are on top because of their level,
        // not because they were used.
        history.seed(frontToBack: windowsOnScreen().filter { !$0.isFloating }.map(\.id))
        observeFrontmostApplication()
    }

    /// Call when Accessibility may have been granted since the last attempt.
    func observeFrontmostApplication() {
        guard let application = NSWorkspace.shared.frontmostApplication else { return }
        applicationDidActivate(pid: application.processIdentifier, bundleID: application.bundleIdentifier)
    }

    /// The switcher is about to activate `target`. Recording it here rather
    /// than waiting for the system keeps fast repeated ⌘Tab taps correct.
    func recordSwitch(to target: WindowInfo, from origin: CGWindowID?) {
        history.recordSwitch(
            to: FocusHistory.Focus(windowID: target.id, pid: target.pid),
            from: origin,
            at: now
        )
    }

    /// What `WindowOrdering` needs to know at this moment.
    func orderingContext() -> WindowOrdering.Context {
        let now = now
        // Without reports from inside the application, focus may have moved
        // unnoticed; the window stack is the better witness then.
        let isFocusKnown = history.focused.map { $0.pid == observedPID } ?? false
        return WindowOrdering.Context(
            focusOrder: history.order,
            focused: isFocusKnown || history.isSwitching(at: now) ? history.focused : nil,
            frontmostPID: history.frontmostPID(reported: reportedFrontmostPID(), at: now),
            appOrder: settings.appOrderBundleIDs
        )
    }

    // MARK: - Events

    private func applicationDidActivate(pid: pid_t, bundleID: String?) {
        let now = now
        guard pid > 0 else { return }
        switch history.confirmSwitch(to: pid, at: now) {
        case .outdated:
            // Must not redirect the observer from the application in front.
            return
        case .current:
            break
        case nil:
            let previous = unobservedPreviousApp(before: pid)
            let fronts = frontWindows(of: [pid, previous].compactMap { $0 })
            if let previous, let window = fronts[previous] {
                history.recordFocusChange(to: FocusHistory.Focus(windowID: window, pid: previous), at: now)
            }
            history.recordActivation(pid: pid, frontWindow: fronts[pid], at: now)
        }
        logOrder("activated \(bundleID ?? String(pid))")

        if let bundleID { settings.noteActivatedApp(bundleID) }
        if observedPID != pid { observedPID = nil }
        // Our own windows are few and always on top; asking ourselves through
        // Accessibility could only deadlock.
        observer.observe(pid: pid == ownPID ? nil : pid)
        onFocusChange?()
    }

    /// The application being left, if nobody told us which of its windows was
    /// used last. The one on top now is the best evidence.
    private func unobservedPreviousApp(before pid: pid_t) -> pid_t? {
        guard let previous = history.activePID, previous != pid else { return nil }
        return history.focused == nil || observedPID != previous ? previous : nil
    }

    private func observerDidAttach(_ report: FocusedWindowObserver.Report) {
        guard history.activePID == report.pid else { return }
        observedPID = report.pid
        guard !history.isSwitching(at: now) else {
            // Either the application has not carried out our switch yet, or
            // the user already moved on. Ask again when that has settled.
            if report.windowID != history.focused?.windowID { observeAgainAfterSwitch(report.pid) }
            return
        }
        // The application knows its focused window before the window stack
        // shows it, so the guess made on activation may need correcting.
        if let focus = switchableFocus(report) {
            history.recordFocusChange(to: focus, at: report.time)
        } else {
            history.recordActivation(pid: report.pid, frontWindow: frontWindows(of: [report.pid])[report.pid], at: now)
        }
        logOrder("observing \(report.pid)")
    }

    private func observeAgainAfterSwitch(_ pid: pid_t) {
        DispatchQueue.main.asyncAfter(deadline: .now() + FocusHistory.switchGraceInterval) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.history.activePID == pid else { return }
                self.observer.observe(pid: pid)
            }
        }
    }

    private func focusDidChange(_ report: FocusedWindowObserver.Report) {
        guard let focus = switchableFocus(report) else { return }
        history.recordFocusChange(to: focus, at: report.time)
        logOrder("focus moved to \(focus.windowID)")
        onFocusChange?()
    }

    /// nil for panels and helper windows the switcher would never show: the
    /// user is still "in" the window next to them.
    private func switchableFocus(_ report: FocusedWindowObserver.Report) -> FocusHistory.Focus? {
        guard let id = report.windowID, let window = WindowServer.window(id) else { return nil }
        var filter = makeFilter(for: [window])
        guard filter.windowInfo(for: window, zIndex: 0) != nil else { return nil }
        return FocusHistory.Focus(windowID: id, pid: report.pid)
    }

    private func logOrder(_ event: String) {
        Log.debug("Focus: \(event); order=\(history.order.prefix(6))")
    }

    // MARK: - Window stack

    private func makeFilter(for windows: [ServerWindow]) -> WindowFilter {
        let scope = WindowFilter.Scope(
            // A window that is just appearing is not on screen yet.
            includeMinimized: true,
            includeOffscreen: true,
            includeAllWindows: settings.includeAllWindows,
            hideOverlays: settings.hideOverlayWindows,
            excludedBundleIDs: settings.excludedBundleIDs,
            includeUnexplained: true
        )
        return WindowFilter(scope: scope, for: windows)
    }

    /// Switchable windows on screen, front to back; only those of `pids` if
    /// given, which spares looking up every other application.
    private func windowsOnScreen(of pids: [pid_t]? = nil) -> [WindowInfo] {
        let windows = WindowServer.windows(onScreenOnly: true)
        var filter = makeFilter(for: windows)
        return windows.enumerated().compactMap { index, window in
            guard pids?.contains(window.pid) ?? true else { return nil }
            return filter.windowInfo(for: window, zIndex: index)
        }
    }

    /// The topmost window of each application, ignoring floating panels
    /// unless there is nothing else.
    private func frontWindows(of pids: [pid_t]) -> [pid_t: CGWindowID] {
        Dictionary(grouping: windowsOnScreen(of: pids), by: \.pid)
            .compactMapValues { windows in (windows.first { !$0.isFloating } ?? windows.first)?.id }
    }

    /// nil when NeoHyperSwitch itself is frontmost without showing a window;
    /// the user then sees, and means, whatever is on top.
    private func reportedFrontmostPID() -> pid_t? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        if pid == ownPID, !NSApp.windows.contains(where: { $0.isVisible && $0.level == .normal }) {
            return nil
        }
        return pid
    }
}
