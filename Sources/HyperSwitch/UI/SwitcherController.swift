import AppKit
import CoreGraphics

@MainActor
final class SwitcherController {
    private let panel: SwitcherPanel
    private let view: SwitcherView
    private let thumbnailService: ThumbnailService
    private let appOrder: AppOrderTracker
    private let iconCache = AppIconCache()

    private var windows: [WindowInfo] = []
    private var images: [CGWindowID: NSImage] = [:]
    private var selectedIndex = 0
    private var searchBuffer = ""
    private var isOpen = false
    private var commitOnCommandRelease = false
    private var commandReleaseTimer: Timer?
    private var prefetchWorkItem: DispatchWorkItem?

    var onVisibilityChanged: ((Bool) -> Void)?
    var onPermissionIssue: ((String) -> Void)?

    init(thumbnailService: ThumbnailService, appOrder: AppOrderTracker) {
        self.thumbnailService = thumbnailService
        self.appOrder = appOrder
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
        let snapshot = WindowEnumerator.snapshot(
            includeOffscreen: false,
            excludedBundleIDs: AppSettings.shared.excludedBundleIDs,
            appOrder: appOrder
        )
        guard !snapshot.isEmpty else { return }
        for window in snapshot {
            _ = iconCache.icon(for: window.bundleID, pid: window.pid)
        }
        thumbnailService.setMaxPixelWidth(AppSettings.shared.thumbnailQuality.maxPixelWidth)
        thumbnailService.prepare(windows: snapshot)
        Log.info("Prefetching previews for \(snapshot.count) on-screen windows")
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

    func showProgrammatically() {
        show(backwards: false, commitOnCommandRelease: false)
    }

    func handleCmdTab(backwards: Bool) {
        if isOpen {
            move(by: backwards ? -1 : 1)
        } else {
            show(backwards: backwards, commitOnCommandRelease: true)
        }
    }

    func handleKeyDown(_ data: KeyEventData) {
        guard isOpen else { return }

        if data.hasCommand {
            if data.keyCode == KeyCode.tab {
                move(by: data.hasShift ? -1 : 1)
            } else if data.keyCode == KeyCode.escape {
                cancel()
            }
            // Other Command shortcuts are deliberately swallowed while the
            // switcher is open; they should not reach the background app.
            return
        }

        switch data.keyCode {
        case KeyCode.escape:
            cancel()
        case KeyCode.returnKey, KeyCode.keypadEnter:
            commit(index: selectedIndex)
        case KeyCode.tab:
            move(by: data.hasShift ? -1 : 1)
        case KeyCode.leftArrow:
            move(by: -1)
        case KeyCode.rightArrow:
            move(by: 1)
        case KeyCode.upArrow:
            move(by: -max(1, view.pageStep))
        case KeyCode.downArrow:
            move(by: max(1, view.pageStep))
        case KeyCode.delete:
            guard !searchBuffer.isEmpty else { return }
            searchBuffer.removeLast()
            selectFirstSearchMatch()
        default:
            guard !data.hasControl, !data.hasOption else { return }
            let text = data.characters
            guard !text.isEmpty else { return }
            let printable = String(
                text.unicodeScalars.filter { scalar in
                    !CharacterSet.controlCharacters.contains(scalar)
                }
            )
            guard !printable.isEmpty else { return }
            guard searchBuffer.count < 64 else { return }
            searchBuffer.append(printable)
            selectFirstSearchMatch()
        }
    }

    func handleCommandReleased() {
        guard isOpen, commitOnCommandRelease else { return }
        stopCommandReleaseMonitor()
        view.reconcileHoverSelection()
        commit(index: selectedIndex)
    }

    func cancel() {
        guard isOpen else { return }
        close()
    }

    func resetOrder() {
        appOrder.reset()
        Log.info("Application order reset")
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

    private func show(backwards: Bool, commitOnCommandRelease: Bool) {
        guard !isOpen else { return }
        let startedAt = ProcessInfo.processInfo.systemUptime

        let snapshot = WindowEnumerator.snapshot(
            includeOffscreen: AppSettings.shared.includeOffscreenWindows,
            excludedBundleIDs: AppSettings.shared.excludedBundleIDs,
            appOrder: appOrder
        )
        let afterSnapshot = ProcessInfo.processInfo.systemUptime
        guard !snapshot.isEmpty else {
            NSSound.beep()
            onVisibilityChanged?(false)
            Log.info("No switchable windows found")
            return
        }

        windows = snapshot
        searchBuffer = ""
        if snapshot.count <= 1 {
            selectedIndex = 0
        } else {
            selectedIndex = backwards ? snapshot.count - 1 : 1
        }
        self.commitOnCommandRelease = commitOnCommandRelease

        images.removeAll(keepingCapacity: true)
        for window in snapshot {
            if let cgImage = thumbnailService.cachedImage(for: window.id) {
                images[window.id] = NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: cgImage.width, height: cgImage.height)
                )
            }
        }
        let afterImages = ProcessInfo.processInfo.systemUptime

        guard let screen = screenUnderMouse() else {
            Log.error("No screen available to show switcher")
            return
        }

        isOpen = true
        panel.show(on: screen)
        let afterPanel = ProcessInfo.processInfo.systemUptime
        view.frame = panel.contentView?.bounds ?? screen.frame
        view.beginSession()
        view.update(
            windows: windows,
            selectedIndex: selectedIndex,
            images: images
        )
        let afterLayout = ProcessInfo.processInfo.systemUptime
        onVisibilityChanged?(true)

        if commitOnCommandRelease {
            startCommandReleaseMonitor()
        }

        thumbnailService.setMaxPixelWidth(AppSettings.shared.thumbnailQuality.maxPixelWidth)
        thumbnailService.beginInteractiveSession(windows: snapshot)

        func milliseconds(_ start: TimeInterval, _ end: TimeInterval) -> Double {
            (end - start) * 1000
        }
        Log.info(String(
            format: "Switcher opened with %d windows on %@, selected=%d, total=%.1fms (snapshot=%.1f images=%.1f panel=%.1f layout=%.1f)",
            snapshot.count,
            screen.localizedName,
            selectedIndex,
            milliseconds(startedAt, afterLayout),
            milliseconds(startedAt, afterSnapshot),
            milliseconds(afterSnapshot, afterImages),
            milliseconds(afterImages, afterPanel),
            milliseconds(afterPanel, afterLayout)
        ))
    }

    private func startCommandReleaseMonitor() {
        stopCommandReleaseMonitor()
        // Primary path is the flagsChanged event from the event tap. This
        // timer is a safety net for two real-world cases:
        //  - the user releases Command before the panel finished opening;
        //  - macOS drops the flagsChanged event while the tap is re-enabled.
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.isOpen, self.commitOnCommandRelease else {
                    self.stopCommandReleaseMonitor()
                    return
                }
                let flags = CGEventSource.flagsState(.combinedSessionState)
                if !flags.contains(.maskCommand) {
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
        isOpen = false
        commitOnCommandRelease = false
        panel.hide()
        view.endSession()
        onVisibilityChanged?(false)
        windows.removeAll(keepingCapacity: true)
        images.removeAll(keepingCapacity: true)
        searchBuffer = ""
        selectedIndex = 0
    }

    private func select(index: Int) {
        guard isOpen, windows.indices.contains(index) else { return }
        selectedIndex = index
        view.select(index: index)
    }

    private func move(by delta: Int) {
        guard isOpen, !windows.isEmpty else { return }
        let count = windows.count
        let normalized = ((selectedIndex + delta) % count + count) % count
        selectedIndex = normalized
        view.select(index: normalized)
    }

    /// Type-to-search in the original switcher is silent: it jumps to the
    /// first matching window without adding a search field to the bar.
    private func selectFirstSearchMatch() {
        guard isOpen, !searchBuffer.isEmpty else { return }
        let needle = searchBuffer
        guard let index = windows.firstIndex(where: { window in
            window.title.localizedCaseInsensitiveContains(needle)
                || window.appName.localizedCaseInsensitiveContains(needle)
                || (window.bundleID?.localizedCaseInsensitiveContains(needle) ?? false)
        }) else {
            NSSound.beep()
            return
        }
        selectedIndex = index
        view.select(index: index)
    }

    private func commit(index: Int?) {
        guard isOpen else { return }
        if index == nil {
            view.reconcileHoverSelection()
        }
        let targetIndex = index ?? selectedIndex
        let target = windows.indices.contains(targetIndex) ? windows[targetIndex] : nil

        close()

        guard let target else { return }
        Log.info("Activating window \(target.id) of \(target.appName): \(target.displayTitle) (index \(targetIndex))")

        // Let the panel leave the screen before the target app activates.
        DispatchQueue.main.async {
            WindowActivator.activate(target)
        }
        // Capture fresh previews after the switch settles so the next open
        // starts with current images instead of the previous session's cache.
        schedulePrefetch(after: 1.2)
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

    private func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }
}
