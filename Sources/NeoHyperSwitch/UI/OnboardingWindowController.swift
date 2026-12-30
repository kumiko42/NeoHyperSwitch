import AppKit

@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let accessibilityStatus = NSTextField(labelWithString: "")
    private let screenStatus = NSTextField(labelWithString: "")
    private let inputStatus = NSTextField(labelWithString: "")
    private let summaryLabel = NSTextField(wrappingLabelWithString: "")

    var onRecheck: (() -> Void)?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 570, height: 470),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = tr("NeoHyperSwitch Setup")
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
        buildContent()
        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        refresh()
        WindowPresenter.bringToFront(window)
        if !Permissions.accessibility {
            Permissions.requestAccessibility()
        }
    }

    func refresh() {
        update(statusLabel: accessibilityStatus, granted: Permissions.accessibility)
        update(statusLabel: screenStatus, granted: Permissions.screenRecording)
        update(statusLabel: inputStatus, granted: Permissions.inputMonitoring)

        if Permissions.accessibility && Permissions.screenRecording {
            summaryLabel.stringValue = tr("All required permissions are granted. If ⌘Tab does not work yet, relaunch NeoHyperSwitch once.")
            summaryLabel.textColor = .systemGreen
        } else {
            summaryLabel.stringValue = tr("Accessibility is required for ⌘Tab and window activation. Screen Recording is required for live previews. macOS may ask for Touch ID or your password when you enable these switches. Input Monitoring is optional on most systems but can help older macOS builds deliver the event tap.")
            summaryLabel.textColor = .secondaryLabelColor
        }
    }

    private func update(statusLabel: NSTextField, granted: Bool) {
        statusLabel.stringValue = granted ? tr("Granted") : tr("Not Granted")
        statusLabel.textColor = granted ? .systemGreen : .systemRed
        statusLabel.font = .systemFont(ofSize: 12, weight: .semibold)
    }

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        let icon = NSImageView()
        icon.image = NSApp.applicationIconImage
        icon.setAccessibilityLabel("NeoHyperSwitch")
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 52).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 52).isActive = true

        let title = NSTextField(labelWithString: tr("Welcome to NeoHyperSwitch"))
        title.font = .systemFont(ofSize: 21, weight: .bold)

        let subtitle = NSTextField(wrappingLabelWithString: tr("A fast, maintained window switcher for macOS."))
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor

        let titleStack = NSStackView(views: [title, subtitle])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 3

        let header = NSStackView(views: [icon, titleStack])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 16

        let permissionStack = NSStackView(views: [
            permissionRow(
                title: tr("Accessibility"),
                detail: tr("Intercept ⌘Tab and raise the selected window."),
                statusLabel: accessibilityStatus,
                action: #selector(openAccessibility)
            ),
            permissionRow(
                title: tr("Screen Recording"),
                detail: tr("Capture live window thumbnails with ScreenCaptureKit."),
                statusLabel: screenStatus,
                action: #selector(openScreenRecording)
            ),
            permissionRow(
                title: tr("Input Monitoring"),
                detail: tr("Optional fallback for receiving global key events."),
                statusLabel: inputStatus,
                action: #selector(openInputMonitoring)
            )
        ])
        permissionStack.orientation = .vertical
        permissionStack.alignment = .width
        permissionStack.spacing = 12

        summaryLabel.font = .systemFont(ofSize: 12)
        summaryLabel.textColor = .secondaryLabelColor

        let recheckButton = NSButton(title: tr("Recheck"), target: self, action: #selector(recheck))
        recheckButton.bezelStyle = .rounded
        let relaunchButton = NSButton(title: tr("Relaunch NeoHyperSwitch"), target: self, action: #selector(relaunch))
        relaunchButton.bezelStyle = .rounded
        let doneButton = NSButton(title: tr("Done"), target: self, action: #selector(done))
        doneButton.bezelStyle = .rounded
        doneButton.keyEquivalent = "\r"

        let spacer = NSView()
        let buttonRow = NSStackView(views: [recheckButton, relaunchButton, spacer, doneButton])
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10
        buttonRow.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [header, permissionStack, summaryLabel, buttonRow])
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 26),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -22),
            buttonRow.heightAnchor.constraint(equalToConstant: 30)
        ])
    }

    private func permissionRow(
        title: String,
        detail: String,
        statusLabel: NSTextField,
        action: Selector
    ) -> NSView {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)

        let detailLabel = NSTextField(wrappingLabelWithString: detail)
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor

        let textStack = NSStackView(views: [titleLabel, detailLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        let button = NSButton(title: tr("Open Settings…"), target: self, action: action)
        button.bezelStyle = .rounded

        // Takes up the slack, so that the texts line up on the left and the
        // buttons on the right.
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)

        let row = NSStackView(views: [textStack, spacer, statusLabel, button])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: 52).isActive = true
        return row
    }

    @objc private func openAccessibility() {
        Permissions.requestAccessibility()
        Permissions.open(.accessibility)
    }

    @objc private func openScreenRecording() {
        Permissions.requestScreenRecording()
        Permissions.open(.screenRecording)
    }

    @objc private func openInputMonitoring() {
        Permissions.requestInputMonitoring()
        Permissions.open(.inputMonitoring)
    }

    @objc private func recheck() {
        refresh()
        onRecheck?()
        refresh()
    }

    @objc private func relaunch() {
        let bundleURL = Bundle.main.bundleURL
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", bundleURL.path]
        try? process.run()
        NSApp.terminate(nil)
    }

    @objc private func done() {
        AppSettings.shared.completedOnboarding = true
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        AppSettings.shared.completedOnboarding = true
    }
}
