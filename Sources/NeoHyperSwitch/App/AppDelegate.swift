import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?

    private let settings = AppSettings.shared
    private let thumbnailService = ThumbnailService()
    private let focusTracker = FocusTracker()

    private var switcher: SwitcherController!
    private var hotKeyTap: HotKeyTap!
    private let secureInputHotKeys = SecureInputHotKeys()
    private var statusBar: StatusBarController!
    private var onboarding: OnboardingWindowController?
    private var preferences: PreferencesWindowController?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var settingsObserver: NSObjectProtocol?
    private var language = AppSettings.shared.language

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        settings.registerDefaults()
        CrashReporter.install()
        ProcessPriority.start()

        Log.info("NeoHyperSwitch launching. \(Permissions.snapshotDescription())")
        Log.info("Bundle: \(Bundle.main.bundlePath)")
        if NSWorkspace.shared.runningApplications.contains(where: {
            $0.bundleIdentifier == "com.bahoom.HyperSwitch"
        }) {
            Log.error("The original HyperSwitch is still running; quit it to avoid duplicate switchers")
        }

        hotKeyTap = HotKeyTap()
        switcher = SwitcherController(thumbnailService: thumbnailService, focusTracker: focusTracker)
        statusBar = StatusBarController()

        focusTracker.onFocusChange = { [weak self] in self?.switcher.focusDidChange() }
        focusTracker.start()
        wireHotKeyTap()
        wireStatusBar()
        wireWorkspaceObservers()
        applySettings()
        settingsObserver = NotificationCenter.default.addObserver(
            forName: AppSettings.changedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.applySettings()
            }
        }

        let tapStarted = hotKeyTap.start()
        secureInputHotKeys.start()
        statusBar.setWarning(!(Permissions.accessibility && Permissions.screenRecording))
        statusBar.refresh()

        if !Permissions.accessibility {
            Log.error("Accessibility is not granted; ⌘Tab interception is unavailable")
        }
        if !Permissions.screenRecording {
            Log.error("Screen Recording is not granted; thumbnails will fall back to app icons")
        }

        if !CommandLine.arguments.contains("--self-test") {
            switcher.warmUp()
        }

        if CommandLine.arguments.contains("--self-test") {
            SelfTest.run(
                thumbnailService: thumbnailService,
                focusTracker: focusTracker,
                tapStarted: tapStarted
            )
            return
        }
        if CommandLine.arguments.contains("--switch-test") {
            SelfTest.runSwitchTest(switcher: switcher)
            return
        }
        if CommandLine.arguments.contains("--ui-test") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.switcher.showProgrammatically()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
                guard let self else { return }
                let url = SelfTest.logDirectory.appendingPathComponent("self-test-panel.png")
                _ = self.switcher.saveSnapshot(to: url)
                NSApp.terminate(nil)
            }
            return
        }

        if !settings.completedOnboarding || !Permissions.accessibility || !Permissions.screenRecording {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.showOnboarding()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyTap?.stop()
        secureInputHotKeys.stop()
        if let settingsObserver {
            NotificationCenter.default.removeObserver(settingsObserver)
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        Log.info("NeoHyperSwitch terminated")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Opening the app again while it is already running (Finder, Spotlight,
    /// Launchpad, `open -a`) shows Preferences. This is the way back in when
    /// both the menu-bar and the Dock icon are hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Log.info("Reopened while running; showing Preferences")
        showPreferences()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            // `hyperswitch-ng://` is the scheme used before the rename.
            guard url.scheme == "neohyperswitch" || url.scheme == "hyperswitch-ng" else { continue }
            switch url.host {
            case "show":
                switcher.showProgrammatically()
            case "hide":
                switcher.cancel()
            case "snapshot":
                let url = SelfTest.logDirectory.appendingPathComponent("self-test-panel.png")
                _ = switcher.saveSnapshot(to: url)
            case "preferences":
                showPreferences()
            case "filters":
                showWindowFilters()
            case "setup":
                showOnboarding()
            default:
                Log.error("Unknown URL command: \(url.absoluteString)")
            }
        }
    }

    // MARK: - Wiring

    private func wireHotKeyTap() {
        hotKeyTap.onCmdTab = { [weak self] shift, currentApp in
            MainActor.assumeIsolated {
                self?.handleSwitcherShortcut(shift: shift, currentApp: currentApp)
            }
        }
        hotKeyTap.onKeyDown = { [weak self] data in
            MainActor.assumeIsolated {
                self?.switcher.handleKeyDown(data)
            }
        }
        // Same entry points while Secure Input blinds the event tap.
        secureInputHotKeys.onHotKey = { [weak self] shift, currentApp in
            self?.handleSwitcherShortcut(shift: shift, currentApp: currentApp)
        }
        secureInputHotKeys.onKeyDown = { [weak self] data in
            self?.switcher.handleKeyDown(data)
        }
        hotKeyTap.onCommandReleased = { [weak self] in
            MainActor.assumeIsolated {
                self?.switcher.handleCommandReleased()
            }
        }
        hotKeyTap.onShiftChanged = { [weak self] isDown in
            MainActor.assumeIsolated {
                self?.switcher.handleShiftChanged(isDown)
            }
        }
        switcher.onVisibilityChanged = { [weak self] open in
            self?.hotKeyTap.setSwitcherOpen(open)
            self?.secureInputHotKeys.setSwitcherOpen(open)
        }
        switcher.onPermissionIssue = { [weak self] message in
            Log.error("Thumbnail permission issue: \(message)")
            self?.statusBar.setWarning(true)
        }
        hotKeyTap.onTapUnavailable = { [weak self] reason in
            MainActor.assumeIsolated {
                Log.error("Event tap unavailable: \(reason)")
                self?.hotKeyTap.stop()
                self?.switcher.cancel()
                self?.statusBar.setWarning(true)
                self?.statusBar.refresh()
            }
        }
    }

    private func handleSwitcherShortcut(shift: Bool, currentApp: Bool) {
        let backwards = shift && settings.shiftCyclesBackwards
        switcher.handleCmdTab(backwards: backwards, currentApp: currentApp)
    }

    private func wireStatusBar() {
        statusBar.onShowSwitcher = { [weak self] in
            self?.switcher.showProgrammatically()
        }
        statusBar.onShowPreferences = { [weak self] in
            self?.showPreferences()
        }
        statusBar.onShowWindowFilters = { [weak self] in
            self?.showWindowFilters()
        }
        statusBar.onShowSetup = { [weak self] in
            self?.showOnboarding()
        }
        statusBar.onRecheckPermissions = { [weak self] in
            self?.recheckPermissions()
        }
        statusBar.onToggleLaunchAtLogin = { [weak self] enabled in
            self?.setLaunchAtLogin(enabled)
        }
        statusBar.onResetOrder = { [weak self] in
            self?.focusTracker.reset()
            Log.info("Window order reset")
        }
        statusBar.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func applySettings() {
        let settings = AppSettings.shared
        let hotKeys = HotKeyConfiguration(
            allWindowsEnabled: settings.allWindowsEnabled,
            allWindowsModifiers: CGEventFlags(rawValue: UInt64(settings.allWindowsModifiers)),
            currentAppEnabled: settings.currentAppEnabled,
            currentAppModifiers: CGEventFlags(rawValue: UInt64(settings.currentAppModifiers)),
            currentAppKeyCode: settings.currentAppKeyCode
        )
        hotKeyTap.configure(hotKeys)
        secureInputHotKeys.configure(hotKeys)
        NSApp.setActivationPolicy(settings.showInDock ? .regular : .accessory)
        statusBar.setVisible(settings.showInMenuBar)
        statusBar.refresh()
        if language != settings.language {
            language = settings.language
            // Not now: the pop-up button that changed it is still in use.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.rebuildWindows() }
            }
        }
    }

    private func wireWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let wake = center.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                Log.info("System woke; restarting event tap")
                self?.hotKeyTap.restart()
            }
        }
        let session = center.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                Log.info("Session became active; restarting event tap")
                self?.hotKeyTap.restart()
            }
        }
        workspaceObservers = [wake, session]
    }

    // MARK: - Windows

    private func showOnboarding() {
        if onboarding == nil {
            let controller = OnboardingWindowController()
            controller.onRecheck = { [weak self] in
                self?.recheckPermissions()
            }
            onboarding = controller
        }
        onboarding?.show()
    }

    /// Their texts are set once, so a new language needs new content.
    private func rebuildWindows() {
        preferences?.rebuild()
        let old = onboarding
        onboarding = nil
        if let window = old?.window, window.isVisible {
            window.close()
            showOnboarding()
        }
    }

    private func showPreferences() {
        if preferences == nil {
            preferences = PreferencesWindowController()
        }
        preferences?.show()
    }

    /// Excluded apps are edited in Preferences → Windows.
    private func showWindowFilters() {
        if preferences == nil {
            preferences = PreferencesWindowController()
        }
        preferences?.show(pane: .windows)
    }

    func recheckPermissions() {
        let started = hotKeyTap.start()
        if !started && Permissions.accessibility {
            hotKeyTap.restart()
        }

        focusTracker.observeFrontmostApplication()
        switcher.refreshAfterPermissionChange()
        statusBar.setWarning(!(Permissions.accessibility && Permissions.screenRecording))
        statusBar.refresh()
        onboarding?.refresh()

        Log.info("Rechecked permissions. tap=\(started) \(Permissions.snapshotDescription())")
    }

    // MARK: - Launch at login

    var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Log.error("Launch at login change failed: \(error.localizedDescription)")
            showAlert(
                title: tr("Could not change launch at login"),
                message: error.localizedDescription + "\n\n"
                    + tr("If NeoHyperSwitch is running from a build folder, move NeoHyperSwitch.app to /Applications and try again.")
            )
        }
        statusBar.refresh()
    }

    private func showAlert(title: String, message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: tr("OK"))
        alert.runModal()
    }
}
