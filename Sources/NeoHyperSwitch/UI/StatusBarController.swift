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
            button.image = NSImage(
                systemSymbolName: "rectangle.on.rectangle",
                accessibilityDescription: "NeoHyperSwitch"
            )
            button.image?.isTemplate = true
            button.toolTip = "NeoHyperSwitch"
        }

        menu.delegate = self
        statusItem.menu = menu
    }

    func setWarning(_ warning: Bool) {
        self.warning = warning
        guard let button = statusItem.button else { return }
        let symbol = warning ? "exclamationmark.triangle.fill" : "rectangle.on.rectangle"
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "NeoHyperSwitch")
        button.image?.isTemplate = true
        button.toolTip = warning
            ? "NeoHyperSwitch needs permissions"
            : "NeoHyperSwitch"
    }

    func setVisible(_ visible: Bool) {
        statusItem.isVisible = visible
    }

    func refresh() {
        menuNeedsUpdate(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let showItem = NSMenuItem(
            title: "Show Switcher",
            action: #selector(showSwitcherAction),
            keyEquivalent: "\t"
        )
        showItem.keyEquivalentModifierMask = [.command]
        showItem.target = self
        menu.addItem(showItem)

        menu.addItem(.separator())

        let setupTitle = Permissions.accessibility && Permissions.screenRecording
            ? "Setup & Permissions…"
            : "Setup Required…"
        let setupItem = NSMenuItem(
            title: setupTitle,
            action: #selector(showSetupAction),
            keyEquivalent: ""
        )
        setupItem.target = self
        menu.addItem(setupItem)

        addPermissionItem(
            title: "Accessibility",
            granted: Permissions.accessibility,
            action: #selector(openAccessibilitySettings)
        )
        addPermissionItem(
            title: "Screen Recording",
            granted: Permissions.screenRecording,
            action: #selector(openScreenRecordingSettings)
        )
        addPermissionItem(
            title: "Input Monitoring",
            granted: Permissions.inputMonitoring,
            action: #selector(openInputMonitoringSettings)
        )

        let recheckItem = NSMenuItem(
            title: "Recheck Permissions",
            action: #selector(recheckAction),
            keyEquivalent: ""
        )
        recheckItem.target = self
        menu.addItem(recheckItem)

        menu.addItem(.separator())

        let prefsItem = NSMenuItem(
            title: "Preferences…",
            action: #selector(preferencesAction),
            keyEquivalent: ","
        )
        prefsItem.target = self
        menu.addItem(prefsItem)

        let filtersItem = NSMenuItem(
            title: "Window Filters…",
            action: #selector(windowFiltersAction),
            keyEquivalent: ""
        )
        filtersItem.target = self
        menu.addItem(filtersItem)

        let loginItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLoginAction),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
        menu.addItem(loginItem)

        let resetItem = NSMenuItem(
            title: "Reset Application Order",
            action: #selector(resetOrderAction),
            keyEquivalent: ""
        )
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(
            title: "About NeoHyperSwitch",
            action: #selector(aboutAction),
            keyEquivalent: ""
        )
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(
            title: "Quit NeoHyperSwitch",
            action: #selector(quitAction),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func addPermissionItem(title: String, granted: Bool, action: Selector) {
        let item = NSMenuItem(
            title: "\(title): \(granted ? "Granted" : "Not Granted")",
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
            .applicationVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0",
            .credits: NSAttributedString(
                string: "A modern, maintained reimplementation of HyperSwitch.\nOriginal HyperSwitch by Christian Baumgart."
            )
        ])
    }

    @objc private func quitAction() {
        onQuit?()
    }
}
