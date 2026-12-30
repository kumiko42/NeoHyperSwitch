import AppKit

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private var warning = false

    var onShowSwitcher: (() -> Void)?
    var onShowPreferences: (() -> Void)?
    var onShowWindowFilters: (() -> Void)?
    var onShowSetup: (() -> Void)?
    var onRecheckPermissions: (() -> Void)?
    var onToggleLaunchAtLogin: ((Bool) -> Void)?
    var onResetOrder: (() -> Void)?
    var onQuit: (() -> Void)?

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.image = StatusBarIcon.image()
            button.setAccessibilityLabel("NeoHyperSwitch")
            button.toolTip = "NeoHyperSwitch"
        }

        menu.delegate = self
        statusItem.menu = menu
    }

    func setWarning(_ warning: Bool) {
        self.warning = warning
        guard let button = statusItem.button else { return }
        button.image = StatusBarIcon.image(warning: warning)
        button.toolTip = warning
            ? tr("NeoHyperSwitch needs permissions")
            : "NeoHyperSwitch"
    }

    func setVisible(_ visible: Bool) {
        statusItem.isVisible = visible
    }

    func refresh() {
        setWarning(warning)
        menuNeedsUpdate(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let showItem = NSMenuItem(
            title: tr("Show Switcher"),
            action: #selector(showSwitcherAction),
            keyEquivalent: "\t"
        )
        showItem.keyEquivalentModifierMask = [.command]
        showItem.target = self
        menu.addItem(showItem)

        menu.addItem(.separator())

        let prefsItem = NSMenuItem(title: tr("Preferences…"), action: #selector(preferencesAction), keyEquivalent: ",")
        prefsItem.keyEquivalentModifierMask = [.command]
        prefsItem.target = self
        menu.addItem(prefsItem)
        let filtersItem = NSMenuItem(title: tr("Window Filters…"), action: #selector(windowFiltersAction), keyEquivalent: "")
        filtersItem.target = self
        menu.addItem(filtersItem)
        menu.addItem(.separator())

        let permissionsItem = NSMenuItem(title: tr("Permissions"), action: nil, keyEquivalent: "")
        let permissionsMenu = NSMenu(title: tr("Permissions"))
        addPermissionItem(to: permissionsMenu, title: tr("Accessibility"), granted: Permissions.accessibility,
                          action: #selector(openAccessibilitySettings))
        addPermissionItem(to: permissionsMenu, title: tr("Screen Recording"), granted: Permissions.screenRecording,
                          action: #selector(openScreenRecordingSettings))
        addPermissionItem(to: permissionsMenu, title: tr("Input Monitoring"), granted: Permissions.inputMonitoring,
                          action: #selector(openInputMonitoringSettings))
        permissionsMenu.addItem(.separator())
        let setupItem = NSMenuItem(title: tr("Setup…"), action: #selector(showSetupAction), keyEquivalent: "")
        setupItem.target = self
        permissionsMenu.addItem(setupItem)
        let recheckItem = NSMenuItem(title: tr("Recheck"), action: #selector(recheckAction), keyEquivalent: "")
        recheckItem.target = self
        permissionsMenu.addItem(recheckItem)
        permissionsItem.submenu = permissionsMenu
        menu.addItem(permissionsItem)

        let loginItem = NSMenuItem(
            title: tr("Launch at Login"),
            action: #selector(toggleLaunchAtLoginAction),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
        menu.addItem(loginItem)

        let resetItem = NSMenuItem(
            title: tr("Reset Window Order"),
            action: #selector(resetOrderAction),
            keyEquivalent: ""
        )
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(
            title: tr("About NeoHyperSwitch"),
            action: #selector(aboutAction),
            keyEquivalent: ""
        )
        aboutItem.target = self
        menu.addItem(aboutItem)
        let updatesItem = NSMenuItem(title: tr("Check for Updates…"), action: #selector(updatesAction), keyEquivalent: "")
        updatesItem.target = self
        menu.addItem(updatesItem)

        let quitItem = NSMenuItem(
            title: tr("Quit NeoHyperSwitch"),
            action: #selector(quitAction),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func addPermissionItem(to menu: NSMenu, title: String, granted: Bool, action: Selector) {
        let item = NSMenuItem(
            title: tr("%@: %@", title, granted ? tr("Granted") : tr("Not Granted")),
            action: action,
            keyEquivalent: ""
        )
        item.target = self
        item.state = granted ? .on : .off
        menu.addItem(item)
    }

    @objc private func showSwitcherAction() {
        onShowSwitcher?()
    }

    @objc private func showSetupAction() {
        onShowSetup?()
    }

    @objc private func openAccessibilitySettings() {
        Permissions.open(.accessibility)
    }

    @objc private func openScreenRecordingSettings() {
        Permissions.open(.screenRecording)
    }

    @objc private func openInputMonitoringSettings() {
        Permissions.open(.inputMonitoring)
    }

    @objc private func recheckAction() {
        onRecheckPermissions?()
    }

    @objc private func preferencesAction() {
        onShowPreferences?()
    }

    @objc private func windowFiltersAction() {
        onShowWindowFilters?()
    }

    @objc private func toggleLaunchAtLoginAction() {
        let newValue = !(AppDelegate.shared?.launchAtLogin ?? false)
        onToggleLaunchAtLogin?(newValue)
        refresh()
    }

    @objc private func resetOrderAction() {
        onResetOrder?()
    }

    @objc private func aboutAction() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "NeoHyperSwitch",
            .applicationIcon: NSApp.applicationIconImage as Any,
            .applicationVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0",
            .credits: NSAttributedString(
                string: AboutPreferencesPane.descriptionText
            )
        ])
    }

    @objc private func updatesAction() {
        ProjectPage.latestRelease.open()
    }

    @objc private func quitAction() {
        onQuit?()
    }
}
