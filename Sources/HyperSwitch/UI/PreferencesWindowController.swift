import AppKit

@MainActor
final class PreferencesWindowController: NSWindowController, NSWindowDelegate, NSTextFieldDelegate {
    private let includeOffscreen = NSButton(
        checkboxWithTitle: "Show windows on other Spaces and minimized windows",
        target: nil,
        action: nil
    )
    private let qualityPopup = NSPopUpButton()
    private let excludedField = NSTextField()
    private let launchAtLogin = NSButton(
        checkboxWithTitle: "Launch HyperSwitch at login",
        target: nil,
        action: nil
    )
    private let hintLabel = NSTextField(wrappingLabelWithString: "")
    private let resetLabel = NSTextField(labelWithString: "")

    var onResetOrder: (() -> Void)?
    var onToggleLaunchAtLogin: ((Bool) -> Void)?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 390),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "HyperSwitch Preferences"
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
        buildContent()
        loadValues()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        loadValues()
        NSApp.activate()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    private func loadValues() {
        let settings = AppSettings.shared
        includeOffscreen.state = settings.includeOffscreenWindows ? .on : .off
        qualityPopup.removeAllItems()
        qualityPopup.addItems(withTitles: ThumbnailQuality.allCases.map(\.title))
        qualityPopup.selectItem(at: settings.thumbnailQuality.rawValue)
        excludedField.stringValue = settings.excludedBundleIDsText
        launchAtLogin.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
        resetLabel.stringValue = ""
    }

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Behavior")
        title.font = .systemFont(ofSize: 13, weight: .bold)
        title.textColor = .secondaryLabelColor

        includeOffscreen.target = self
        includeOffscreen.action = #selector(includeOffscreenChanged)

        let qualityLabel = NSTextField(labelWithString: "Thumbnail quality")
        let qualityRow = NSStackView(views: [qualityLabel, qualityPopup])
        qualityRow.orientation = .horizontal
        qualityRow.alignment = .centerY
        qualityRow.spacing = 12
        qualityLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        qualityPopup.target = self
        qualityPopup.action = #selector(qualityChanged)

        let excludedTitle = NSTextField(labelWithString: "Excluded applications (bundle identifiers, one per line)")
        excludedTitle.font = .systemFont(ofSize: 12, weight: .medium)
        excludedField.placeholderString = "com.example.app"
        excludedField.delegate = self
        excludedField.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        hintLabel.stringValue = "The switcher reads the window list directly from CoreGraphics, so opening it stays fast even when an app is busy. Thumbnails are captured asynchronously and cached."
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor

        launchAtLogin.target = self
        launchAtLogin.action = #selector(launchAtLoginChanged)

        let resetButton = NSButton(title: "Reset Application Order", target: self, action: #selector(resetOrder))
        resetButton.bezelStyle = .rounded
        resetLabel.font = .systemFont(ofSize: 11)
        resetLabel.textColor = .systemGreen

        let resetRow = NSStackView(views: [resetButton, resetLabel])
        resetRow.orientation = .horizontal
        resetRow.alignment = .centerY
        resetRow.spacing = 10

        let doneButton = NSButton(title: "Done", target: self, action: #selector(done))
        doneButton.bezelStyle = .rounded
        doneButton.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttonRow = NSStackView(views: [spacer, doneButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 8

        let stack = NSStackView(views: [
            title,
            includeOffscreen,
            qualityRow,
            excludedTitle,
            excludedField,
            hintLabel,
            launchAtLogin,
            resetRow,
            buttonRow
        ])
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -26),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -20),
            excludedField.heightAnchor.constraint(equalToConstant: 64)
        ])
    }

    @objc private func includeOffscreenChanged() {
        AppSettings.shared.includeOffscreenWindows = includeOffscreen.state == .on
    }

    @objc private func qualityChanged() {
        let quality = ThumbnailQuality(rawValue: qualityPopup.indexOfSelectedItem) ?? .medium
        AppSettings.shared.thumbnailQuality = quality
    }

    @objc private func launchAtLoginChanged() {
        let enabled = launchAtLogin.state == .on
        onToggleLaunchAtLogin?(enabled)
        DispatchQueue.main.async { [weak self] in
            self?.launchAtLogin.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
        }
    }

    @objc private func resetOrder() {
        onResetOrder?()
        resetLabel.stringValue = "Reset."
    }

    @objc private func done() {
        window?.close()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        AppSettings.shared.excludedBundleIDsText = excludedField.stringValue
    }

    func windowWillClose(_ notification: Notification) {
        AppSettings.shared.excludedBundleIDsText = excludedField.stringValue
        NSApp.hide(nil)
    }
}
