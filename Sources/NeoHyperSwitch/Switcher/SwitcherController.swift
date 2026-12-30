import AppKit
import CoreGraphics

/// Owns one switcher session from ⌘Tab to ⌘ release.
///
/// A session has two phases:
///  - **pending**: the window list is enumerated, a selection is made and the
///    panel is laid out off screen, but nothing is drawn yet;
///  - **visible**: the panel is on screen.
/// The panel is revealed only after `AppSettings.showDelayMS`. Releasing ⌘
/// while the session is still pending commits the selection directly, so a
/// quick ⌘Tab switches to the previous window without the panel flashing,
/// while holding ⌘ shows the switcher after a barely noticeable delay. This
/// is the same trade-off the system switcher and the original HyperSwitch
/// make.
@MainActor
final class SwitcherController {
    private let panel: SwitcherPanel
    private let view: SwitcherView
    private let thumbnailService: ThumbnailService
    private let focusTracker: FocusTracker
    private let iconCache = AppIconCache()

    private var snapshot = WindowSnapshot()
    private var windows: [WindowInfo] { snapshot.windows }
    private var images: [CGWindowID: NSImage] = [:]
    private var selectedIndex = 0
    /// Created with the first letter typed in a session.
    private var search: WindowSearch?
    /// A session is in progress (pending or visible).
    private var isOpen = false
    /// The panel is actually on screen.
    private var isPanelVisible = false
    private var revealWorkItem: DispatchWorkItem?
    private var needsLayout = false
    private var sessionScreen: NSScreen?
    private var sessionStartedAt: TimeInterval = 0
    private var commitOnCommandRelease = false
    /// The modifier that keeps this session open: ⌘ unless configured
    /// otherwise, none if the switcher was opened from the menu or by URL.
    private var heldModifiers: CGEventFlags = []
    private var commandReleaseTimer: Timer?
    private var shiftRepeatTimer: Timer?
    private var prefetchWorkItem: DispatchWorkItem?
    private var focusCaptureWorkItem: DispatchWorkItem?
    private var globalClickMonitor: Any?
    private var lastShiftStepTime: TimeInterval = 0
    private var suppressShiftStepUntil: TimeInterval = 0

    var onVisibilityChanged: ((Bool) -> Void)?
    var onPermissionIssue: ((String) -> Void)?

    init(thumbnailService: ThumbnailService, focusTracker: FocusTracker) {
        self.thumbnailService = thumbnailService
        self.focusTracker = focusTracker
        self.panel = SwitcherPanel()
        self.view = SwitcherView()

        panel.contentView = view
        panel.onCancel = { [weak self] in self?.cancel() }

        view.onCancel = { [weak self] in self?.cancel() }
        view.onSelect = { [weak self] index in self?.select(index: index) }
        view.onActivate = { [weak self] index in self?.commit(index: index) }
        view.iconProvider = { [weak self] window in
            self?.iconCache.icon(for: window.bundleID, pid: window.pid)
                ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
                ?? NSImage()
        }

        thumbnailService.onThumbnail = { [weak self] windowID, cgImage in
            Task { @MainActor [weak self] in
                self?.applyThumbnail(windowID: windowID, cgImage: cgImage)
            }
        }
        thumbnailService.onError = { [weak self] message in
            Task { @MainActor [weak self] in
                if message.lowercased().contains("permission") {
                    self?.onPermissionIssue?(message)
                }
            }
        }
    }

    var isVisible: Bool { isOpen }

    func warmUp() {
        thumbnailService.warmUp()
        // Keep application launch responsive; prefetch starts on the next
        // main-run-loop turn and only warms the cache.
        DispatchQueue.main.async { [weak self] in
            self?.prefetchPreviews()
        }
    }

    func refreshAfterPermissionChange() {
        thumbnailService.resetAfterPermissionChange()
        prefetchPreviews()
    }

    private func prefetchPreviews() {
        guard Permissions.screenRecording else { return }
        let screen = ScreenLocator.switcherScreen()
        let windows = WindowEnumerator.snapshot(
            .fromSettings(screenFrame: screen.map(ScreenLocator.quartzFrame)),
            focusTracker: focusTracker
        ).windows
        guard !windows.isEmpty else { return }
        for window in windows {
            _ = iconCache.icon(for: window.bundleID, pid: window.pid)
        }
        thumbnailService.setBackingScale(screen?.backingScaleFactor ?? 2)
        thumbnailService.setMaxPixelWidth(AppSettings.shared.thumbnailQuality.maxPixelWidth)
        thumbnailService.prepare(windows: windows)
        Log.info("Prefetching previews for \(windows.count) on-screen windows")
    }

    private func schedulePrefetch(after delay: TimeInterval) {
        prefetchWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.prefetchPreviews()
            }
        }
        prefetchWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Captures the window the user has just moved to. Some applications can
    /// only be captured while nothing covers them.
    func focusDidChange() {
        captureCurrentWindow(after: 1, isRetry: false)
    }

    /// Tries once more if there is still no preview: a window that was covered
    /// may take a moment to draw again.
    private func captureCurrentWindow(after delay: TimeInterval, isRetry: Bool) {
        focusCaptureWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isOpen, Permissions.screenRecording else { return }
                let snapshot = WindowEnumerator.snapshot(.fromSettings(screenFrame: nil), focusTracker: self.focusTracker)
                guard let current = snapshot.windows.first(where: { $0.id == snapshot.currentID }) else { return }
                if isRetry, self.thumbnailService.cachedImage(for: current.id) != nil { return }
                self.thumbnailService.prepare(windows: [current])
                if !isRetry { self.captureCurrentWindow(after: 2, isRetry: true) }
            }
        }
        focusCaptureWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func showProgrammatically() {
        show(backwards: false, currentAppOnly: false, heldModifiers: [], revealDelay: 0)
    }

    func handleCmdTab(backwards: Bool, currentApp: Bool) {
        if isOpen {
            move(by: backwards ? -1 : 1)
        } else {
            let settings = AppSettings.shared
            let modifiers = currentApp ? settings.currentAppModifiers : settings.allWindowsModifiers
            show(
                backwards: backwards,
                currentAppOnly: currentApp,
                heldModifiers: CGEventFlags(rawValue: UInt64(modifiers)),
                revealDelay: Double(AppSettings.shared.showDelayMS) / 1000
            )
        }
    }

    func handleKeyDown(_ data: KeyEventData) {
        guard isOpen else { return }

        // The shortcut's own modifier is held all the time and means nothing.
        // Anything with another one is not for us, but is still swallowed: it
        // should not reach the application behind the switcher.
        let shortcutKeys: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate]
        let modifiers = data.modifiers.intersection(shortcutKeys)
        let isCurrentAppKey = !modifiers.isEmpty && data.keyCode == AppSettings.shared.currentAppKeyCode
        let isCycleKey = data.keyCode == KeyCode.tab || isCurrentAppKey

        // Cycling goes on invisibly while the reveal delay runs; any other
        // navigation or search key means the user wants to see the panel.
        let isCommitOrCancel = [KeyCode.escape, KeyCode.returnKey, KeyCode.keypadEnter].contains(data.keyCode)
        if !isPanelVisible, !isCycleKey, !isCommitOrCancel {
            revealPanel()
        }

        switch data.keyCode {
        case _ where isCycleKey:
            handleTabKey(backwards: data.hasShift)
        case KeyCode.escape:
            cancel()
        case KeyCode.returnKey, KeyCode.keypadEnter:
            commit(index: selectedIndex)
        case KeyCode.leftArrow:
            move(by: -1)
        case KeyCode.rightArrow:
            move(by: 1)
        case KeyCode.upArrow:
            moveVertically(down: false)
        case KeyCode.downArrow:
            moveVertically(down: true)
        case KeyCode.delete:
            selectSearchResult { $0.deleteLast(at: $2) }
        default:
            guard modifiers.isSubset(of: heldModifiers) else { return }
            let text = KeyboardLayout.text(for: data.keyCode, shift: data.hasShift)
            guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return }
            if !selectSearchResult({ $0.type(text, selected: $1, at: $2) }) { NSSound.beep() }
        }
    }

    /// Typing is silent: it jumps to the best match without a search field.
    @discardableResult
    private func selectSearchResult(_ find: (inout WindowSearch, Int, TimeInterval) -> Int?) -> Bool {
        var search = self.search ?? WindowSearch(windows: windows, currentID: snapshot.currentID)
        let result = find(&search, selectedIndex, ProcessInfo.processInfo.systemUptime)
        self.search = search
        guard let result else { return false }
        selectedIndex = result
        view.selectFromKeyboard(index: result)
        return true
    }

    func handleCommandReleased() {
        guard isOpen, commitOnCommandRelease else { return }
        stopCommandReleaseMonitor()
        stopShiftRepeatTimer()
        if isPanelVisible {
            view.reconcileHoverSelection()
        }
        commit(index: selectedIndex)
    }

    func handleShiftChanged(_ isDown: Bool) {
        guard isOpen else { return }
        guard AppSettings.shared.shiftCyclesBackwards else { return }

        if isDown {
            let now = ProcessInfo.processInfo.systemUptime
            if now >= suppressShiftStepUntil {
                triggerBackwardStep()
            }
            startShiftRepeatTimer()
        } else {
            stopShiftRepeatTimer()
        }
    }

    private func handleTabKey(backwards: Bool) {
        guard backwards, AppSettings.shared.shiftCyclesBackwards else {
            move(by: 1)
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastShiftStepTime >= 0.15 else { return }
        triggerBackwardStep()
    }

    private func triggerBackwardStep() {
        guard isOpen, !windows.isEmpty else { return }
        lastShiftStepTime = ProcessInfo.processInfo.systemUptime
        move(by: -1)
    }

    private func startShiftRepeatTimer() {
        stopShiftRepeatTimer()
        guard isOpen, AppSettings.shared.shiftCyclesBackwards else { return }

        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.triggerBackwardStep()
            }
        }
        timer.fireDate = Date().addingTimeInterval(0.35)
        RunLoop.main.add(timer, forMode: .common)
        shiftRepeatTimer = timer
    }

    private func stopShiftRepeatTimer() {
        shiftRepeatTimer?.invalidate()
        shiftRepeatTimer = nil
    }

    func cancel() {
        guard isOpen else { return }
        close()
    }

    @discardableResult
    func saveSnapshot(to url: URL) -> Bool {
        guard isOpen, let content = panel.contentView else { return false }
        let bounds = content.bounds
        guard bounds.width > 1, bounds.height > 1 else { return false }
        guard let representation = content.bitmapImageRepForCachingDisplay(in: bounds) else {
            return false
        }
        content.cacheDisplay(in: bounds, to: representation)
        guard let data = representation.representation(using: .png, properties: [:]) else {
            return false
        }
        do {
            try data.write(to: url)
            Log.info("Panel snapshot written to \(url.path)")
            return true
        } catch {
            Log.error("Panel snapshot failed: \(error.localizedDescription)")
            return false
        }
    }

    private func show(
        backwards: Bool,
        currentAppOnly: Bool,
        heldModifiers: CGEventFlags,
        revealDelay: TimeInterval
    ) {
        guard !isOpen else { return }
        prefetchWorkItem?.cancel()
        prefetchWorkItem = nil
        let startedAt = ProcessInfo.processInfo.systemUptime
        guard let screen = ScreenLocator.switcherScreen() else {
            Log.error("No screen available to show switcher")
            onVisibilityChanged?(false)
            return
        }

        let snapshot = WindowEnumerator.snapshot(
            .fromSettings(
                screenFrame: ScreenLocator.quartzFrame(for: screen),
                frontmostAppOnly: currentAppOnly
            ),
            focusTracker: focusTracker
        )
        let afterSnapshot = ProcessInfo.processInfo.systemUptime
        guard !snapshot.windows.isEmpty else {
            NSSound.beep()
            onVisibilityChanged?(false)
            Log.info("No switchable windows found")
            return
        }

        self.snapshot = snapshot
        search = nil
        selectedIndex = snapshot.initialIndex(backwards: backwards)
        self.heldModifiers = heldModifiers
        commitOnCommandRelease = !heldModifiers.isEmpty

        images.removeAll(keepingCapacity: true)

        isOpen = true
        isPanelVisible = false
        sessionStartedAt = startedAt
        ProcessPriority.beginInteractiveSession()
        // From here on the event tap routes every key to this session.
        onVisibilityChanged?(true)

        let now = ProcessInfo.processInfo.systemUptime
        if backwards {
            lastShiftStepTime = now
            suppressShiftStepUntil = now + 0.25
        }
        if commitOnCommandRelease {
            startCommandReleaseMonitor()
        }
        // Covers the pending phase too: clicking another window before the
        // panel appears must cancel instead of switching on ⌘ release.
        startGlobalClickMonitor()

        if commitOnCommandRelease,
           AppSettings.shared.shiftCyclesBackwards,
           NSEvent.modifierFlags.contains(.shift) {
            startShiftRepeatTimer()
        }

        // Laying out the strip costs 10–60 ms. Do it on the next run-loop
        // turn instead of right now: if ⌘ was already released (a quick tap),
        // that event is processed first and the switch happens without any
        // layout or capture at all. Otherwise the panel is ready long before
        // the reveal.
        sessionScreen = screen
        needsLayout = true
        DispatchQueue.main.async { [weak self] in
            self?.preparePanelIfNeeded()
        }

        Log.info(String(
            format: "Session started with %d windows on %@, selected=%d, prepared in %.1fms (snapshot=%.1f), reveal in %.0fms",
            windows.count,
            screen.localizedName,
            selectedIndex,
            (ProcessInfo.processInfo.systemUptime - startedAt) * 1000,
            (afterSnapshot - startedAt) * 1000,
            revealDelay * 1000
        ))

        if revealDelay <= 0 {
            revealPanel()
        } else {
            let item = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.revealPanel()
                }
            }
            revealWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + revealDelay, execute: item)
        }
    }

    /// Lays the strip out off screen for the current session (once), with the
    /// previews we already have, and requests fresh ones.
    private func preparePanelIfNeeded() {
        guard isOpen, needsLayout, let screen = sessionScreen else { return }
        needsLayout = false
        let startedAt = ProcessInfo.processInfo.systemUptime
        for window in windows {
            guard let cgImage = thumbnailService.cachedImage(for: window.id) else { continue }
            images[window.id] = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }
        panel.prepare(on: screen)
        view.frame = panel.contentView?.bounds ?? NSRect(origin: .zero, size: screen.frame.size)
        view.beginSession()
        view.setItemWidth(CGFloat(AppSettings.shared.thumbnailSize))
        view.largeAppIcons = AppSettings.shared.showLargeAppIcons
        view.appIconBadge = AppSettings.shared.appIconBadge
        view.setTheme(AppSettings.shared.appearanceTheme)
        view.update(windows: windows, selectedIndex: selectedIndex, images: images)
        Log.debug(String(format: "Strip laid out in %.1fms", (ProcessInfo.processInfo.systemUptime - startedAt) * 1000))

        thumbnailService.setBackingScale(screen.backingScaleFactor)
        thumbnailService.setMaxPixelWidth(AppSettings.shared.thumbnailQuality.maxPixelWidth)
        thumbnailService.beginInteractiveSession(windows: windows)
    }

    /// Second phase of a session: put the prepared panel on screen.
    private func revealPanel() {
        revealWorkItem?.cancel()
        revealWorkItem = nil
        guard isOpen, !isPanelVisible else { return }
        preparePanelIfNeeded()
        isPanelVisible = true
        view.rearmHoverGate()
        panel.reveal()
        Log.debug(String(
            format: "Panel revealed %.1fms after ⌘Tab",
            (ProcessInfo.processInfo.systemUptime - sessionStartedAt) * 1000
        ))
    }

    private func startCommandReleaseMonitor() {
        stopCommandReleaseMonitor()
        // Primary path is the flagsChanged event from the event tap. This
        // timer is a safety net for two real-world cases:
        //  - the user releases the modifier before the panel finished opening;
        //  - macOS drops the flagsChanged event while the tap is re-enabled.
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.isOpen, self.commitOnCommandRelease else {
                    self.stopCommandReleaseMonitor()
                    return
                }
                let flags = CGEventSource.flagsState(.combinedSessionState)
                if !flags.contains(self.heldModifiers) {
                    self.stopCommandReleaseMonitor()
                    self.commit(index: nil)
                }
            }
        }
        // Ignore the first ~120 ms so a briefly stale CGEventSource flag state
        // cannot close the panel before the user has even seen it.
        timer.fireDate = Date().addingTimeInterval(0.12)
        RunLoop.main.add(timer, forMode: .common)
        commandReleaseTimer = timer
    }

    private func stopCommandReleaseMonitor() {
        commandReleaseTimer?.invalidate()
        commandReleaseTimer = nil
    }

    private func close() {
        guard isOpen else { return }
        stopCommandReleaseMonitor()
        stopShiftRepeatTimer()
        stopGlobalClickMonitor()
        revealWorkItem?.cancel()
        revealWorkItem = nil
        let wasVisible = isPanelVisible
        needsLayout = false
        sessionScreen = nil
        isOpen = false
        isPanelVisible = false
        commitOnCommandRelease = false
        let animated = wasVisible && AppSettings.shared.hideAnimation == .fade
        panel.hide(animated: animated)
        onVisibilityChanged?(false)
        ProcessPriority.endInteractiveSession()

        if animated {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
                guard let self, !self.isOpen else { return }
                self.clearSessionData()
            }
        } else {
            clearSessionData()
        }
    }

    private func clearSessionData() {
        view.endSession()
        snapshot = WindowSnapshot()
        images.removeAll(keepingCapacity: true)
        search = nil
        selectedIndex = 0
    }

    private func startGlobalClickMonitor() {
        stopGlobalClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.cancel()
            }
        }
    }

    private func stopGlobalClickMonitor() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
    }

    private func select(index: Int) {
        // Hover only counts once the user can actually see the cards.
        guard isOpen, isPanelVisible, windows.indices.contains(index) else { return }
        selectedIndex = index
        view.select(index: index)
    }

    private func move(by delta: Int) {
        guard isOpen, !windows.isEmpty else { return }
        let count = windows.count
        let normalized = ((selectedIndex + delta) % count + count) % count
        selectedIndex = normalized
        view.selectFromKeyboard(index: normalized)
    }

    /// ↑ / ↓ move one grid row, wrapping to the same column.
    private func moveVertically(down: Bool) {
        guard isOpen, !windows.isEmpty else { return }
        selectedIndex = view.verticalNeighbor(of: selectedIndex, down: down)
        view.selectFromKeyboard(index: selectedIndex)
    }

    private func commit(index: Int?) {
        guard isOpen else { return }
        let quickSwitch = !isPanelVisible
        if index == nil, isPanelVisible {
            view.reconcileHoverSelection()
        }
        let targetIndex = index ?? selectedIndex
        let target = windows.indices.contains(targetIndex) ? windows[targetIndex] : nil
        let origin = snapshot.currentID
        let heldFor = (ProcessInfo.processInfo.systemUptime - sessionStartedAt) * 1000

        close()

        guard let target else { return }
        Log.info(String(
            format: "%@ to window %u of %@ (index %d) after %.0fms",
            quickSwitch ? "Quick switch" : "Switching",
            target.id,
            target.appName,
            targetIndex,
            heldFor
        ))

        focusTracker.recordSwitch(to: target, from: origin)
        // No artificial delay: the panel is non-activating, so the target app
        // can be brought forward in the same run-loop turn the panel leaves.
        if target.pid == ProcessInfo.processInfo.processIdentifier {
            activateOwnWindow(target)
        } else {
            WindowActivator.activate(target)
        }
        // Capture fresh previews after the switch settles so the next open
        // starts with current images instead of the previous session's cache.
        schedulePrefetch(after: 1.2)
    }

    /// Our own Preferences / Setup windows (listed in "all windows" mode).
    private func activateOwnWindow(_ target: WindowInfo) {
        guard let window = NSApp.windows.first(where: { $0.windowNumber == Int(target.id) }) else {
            return
        }
        WindowPresenter.bringToFront(window)
    }

    private func applyThumbnail(windowID: CGWindowID, cgImage: CGImage) {
        guard isOpen else { return }
        guard windows.contains(where: { $0.id == windowID }) else { return }
        let image = NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
        images[windowID] = image
        view.setImage(image, for: windowID)
    }
}
