import AppKit
import ServiceManagement

@MainActor
final class PreferencesWindowController: NSWindowController, NSWindowDelegate {
    private let tabView = NSTabView()

    // General
    private let runInBackground = NSButton(
        checkboxWithTitle: "Run HyperSwitch in the background",
        target: nil,
        action: nil
    )
    private let allWindowsEnabled = NSButton(
        checkboxWithTitle: "all windows:",
        target: nil,
        action: nil
    )
    private let allModifiersPopup = NSPopUpButton()
    private let currentAppEnabled = NSButton(
        checkboxWithTitle: "current app's windows:",
        target: nil,
        action: nil
    )
    private let currentAppModifiersPopup = NSPopUpButton()
    private let delayField = NSTextField(string: "60")
    private let delayStepper = NSStepper()
    private let screenPopup = NSPopUpButton()
    private let includeSpaces = NSButton(
        checkboxWithTitle: "Include windows from other spaces",
        target: nil,
        action: nil
    )
    private let includeScreens = NSButton(
        checkboxWithTitle: "Include windows from other screens",
        target: nil,
        action: nil
    )
    private let shiftCyclesBackwards = NSButton(
        checkboxWithTitle: "Use shift to cycle backwards",
        target: nil,
        action: nil
    )

    // Appearance
    private let thumbnailSlider = NSSlider()
    private let thumbnailValueLabel = NSTextField(labelWithString: "")
    private let qualityPopup = NSPopUpButton()
    private let hideAnimationPopup = NSPopUpButton()
    private let showInDock = NSButton(checkboxWithTitle: "the Dock", target: nil, action: nil)
    private let showInMenuBar = NSButton(checkboxWithTitle: "the menu bar", target: nil, action: nil)
    private let themePopup = NSPopUpButton()
    private let largeAppIcons = NSButton(checkboxWithTitle: "Show large app icons", target: nil, action: nil)

    private let aboutVersion = NSTextField(labelWithString: "")

    private var isLoading = false

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 600),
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

    // MARK: - Layout

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        tabView.translatesAutoresizingMaskIntoConstraints = false
        tabView.tabViewType = .topTabsBezelBorder
        contentView.addSubview(tabView)

        addTab(title: "General", view: makeGeneralView())
        addTab(title: "App Switcher", view: makeAppSwitcherView())
        addTab(title: "Appearance", view: makeAppearanceView())
        addTab(title: "About", view: makeAboutView())

        let doneButton = NSButton(title: "Done", target: self, action: #selector(done))
        doneButton.bezelStyle = .rounded
        doneButton.keyEquivalent = "\r"
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(doneButton)

        NSLayoutConstraint.activate([
            tabView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18),
            tabView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),
            tabView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            tabView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -48),
            doneButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            doneButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16)
        ])
    }

    private func addTab(title: String, view: NSView) {
        let item = NSTabViewItem(identifier: title)
        item.label = title
        item.view = view
        tabView.addTabViewItem(item)
    }

    private func makeGeneralView() -> NSView {
        runInBackground.target = self
        runInBackground.action = #selector(runInBackgroundChanged)

        let backgroundHint = NSTextField(
            wrappingLabelWithString: "If enabled, HyperSwitch keeps running in the background and is automatically started when you log in."
        )
        backgroundHint.font = .systemFont(ofSize: 11)
        backgroundHint.textColor = .secondaryLabelColor
        backgroundHint.preferredMaxLayoutWidth = 560

        let activationTitle = sectionLabel("Activate the window switcher for")

        allModifiersPopup.addItems(withTitles: ["⌘ Command", "⌃ Control", "⌥ Option"])
        allModifiersPopup.target = self
        allModifiersPopup.action = #selector(generalChanged)
        allWindowsEnabled.target = self
        allWindowsEnabled.action = #selector(generalChanged)
        let allRow = row(
            leading: allWindowsEnabled,
            trailing: NSStackView(views: [
                allModifiersPopup,
                NSTextField(labelWithString: "+ ⇥ (Tab)")
            ])
        )

        currentAppEnabled.target = self
        currentAppEnabled.action = #selector(generalChanged)
        currentAppModifiersPopup.addItems(withTitles: ["⌘ Command", "⌃ Control", "⌥ Option"])
        currentAppModifiersPopup.target = self
        currentAppModifiersPopup.action = #selector(generalChanged)
        let currentRow = row(
            leading: currentAppEnabled,
            trailing: NSStackView(views: [
                currentAppModifiersPopup,
                NSTextField(labelWithString: "+ § / `")
            ])
        )

        delayField.alignment = .right
        delayField.target = self
        delayField.action = #selector(delayFieldChanged)
        delayField.widthAnchor.constraint(equalToConstant: 64).isActive = true
        delayStepper.minValue = 0
        delayStepper.maxValue = 1000
        delayStepper.increment = 10
        delayStepper.target = self
        delayStepper.action = #selector(delayStepperChanged)
        let delayRow = row(
            leading: NSTextField(labelWithString: "Delay activation for"),
            trailing: NSStackView(views: [
                delayField,
                delayStepper,
                NSTextField(labelWithString: "ms")
            ])
        )

        screenPopup.addItems(withTitles: ScreenChoice.allCases.map(\.title))
        screenPopup.target = self
        screenPopup.action = #selector(generalChanged)
        let screenRow = row(
            leading: NSTextField(labelWithString: "Show on Screen:"),
            trailing: screenPopup
        )

        for button in [includeSpaces, includeScreens, shiftCyclesBackwards] {
            button.target = self
            button.action = #selector(generalChanged)
        }

        let fullPreview = NSButton(
            checkboxWithTitle: "Show full size previews on hover",
            target: nil,
            action: nil
        )
        fullPreview.state = .off
        fullPreview.isEnabled = false
        fullPreview.toolTip = "Full-size hover preview is not implemented in this build."

        for button in [runInBackground, allWindowsEnabled, currentAppEnabled, includeSpaces, includeScreens, shiftCyclesBackwards, fullPreview] {
            button.alignment = .left
        }

        let stack = NSStackView(views: [
            runInBackground,
            backgroundHint,
            separator(),
            activationTitle,
            allRow,
            currentRow,
            delayRow,
            screenRow,
            separator(),
            includeSpaces,
            includeScreens,
            fullPreview,
            shiftCyclesBackwards
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        return padded(stack)
    }

    private func makeAppSwitcherView() -> NSView {
        let previews = NSButton(
            checkboxWithTitle: "Show window previews on the app switcher (⌘ + Tab)",
            target: nil,
            action: nil
        )
        previews.state = .on
        previews.isEnabled = false

        let hint = NSTextField(
            wrappingLabelWithString: "Use the § / ` key or your arrow keys to switch windows. This build always uses the compact window-preview strip; legacy app-icon and delayed-activation modes are not used."
        )
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 560

        let firstDelay = disabledNumberRow("Delay activation for", value: "400", suffix: "ms on first activation")
        let subsequentDelay = disabledNumberRow("", value: "300", suffix: "ms on subsequent activations")

        let openDefault = NSButton(
            checkboxWithTitle: "When activating an app without windows, try to open the default window",
            target: nil,
            action: nil
        )
        openDefault.state = .on
        openDefault.isEnabled = false

        let autoActivate = NSButton(
            checkboxWithTitle: "Automatically activate the current app after",
            target: nil,
            action: nil
        )
        autoActivate.isEnabled = false
        let autoDelay = NSTextField(labelWithString: "500 ms")
        autoDelay.textColor = .secondaryLabelColor

        let autoRow = row(leading: autoActivate, trailing: autoDelay)

        for button in [previews, openDefault, autoActivate] {
            button.alignment = .left
        }

        let stack = NSStackView(views: [
            previews,
            hint,
            separator(),
            firstDelay,
            subsequentDelay,
            separator(),
            openDefault,
            autoRow
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        return padded(stack)
    }

    private func makeAppearanceView() -> NSView {
        thumbnailSlider.minValue = 120
        thumbnailSlider.maxValue = 240
        thumbnailSlider.target = self
        thumbnailSlider.action = #selector(thumbnailSizeChanged)
        thumbnailSlider.isContinuous = true
        thumbnailValueLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        thumbnailValueLabel.textColor = .secondaryLabelColor
        let sizeRow = row(
            leading: NSTextField(labelWithString: "Thumbnail size:"),
            trailing: NSStackView(views: [
                NSTextField(labelWithString: "Small"),
                thumbnailSlider,
                NSTextField(labelWithString: "Large"),
                thumbnailValueLabel
            ])
        )

        qualityPopup.addItems(withTitles: ThumbnailQuality.allCases.map(\.title))
        qualityPopup.target = self
        qualityPopup.action = #selector(appearanceChanged)
        let qualityRow = row(
            leading: NSTextField(labelWithString: "Quality:"),
            trailing: qualityPopup
        )

        hideAnimationPopup.addItems(withTitles: HideAnimation.allCases.map(\.title))
        hideAnimationPopup.target = self
        hideAnimationPopup.action = #selector(appearanceChanged)
        let hideRow = row(
            leading: NSTextField(labelWithString: "Hide animation:"),
            trailing: hideAnimationPopup
        )

        for button in [showInDock, showInMenuBar, largeAppIcons] {
            button.target = self
            button.action = #selector(appearanceChanged)
            button.alignment = .left
        }
        let dockRow = row(
            leading: NSTextField(labelWithString: "Show HyperSwitch in"),
            trailing: NSStackView(views: [showInDock, showInMenuBar])
        )

        themePopup.addItems(withTitles: AppearanceTheme.allCases.map(\.title))
        themePopup.target = self
        themePopup.action = #selector(appearanceChanged)
        let themeRow = row(
            leading: NSTextField(labelWithString: "Appearance:"),
            trailing: themePopup
        )

        let note = NSTextField(
            wrappingLabelWithString: "The legacy background-color and blur controls are not part of this build; the strip uses a tuned translucent dark/light background."
        )
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 560

        let stack = NSStackView(views: [
            sizeRow,
            qualityRow,
            hideRow,
            separator(),
            dockRow,
            themeRow,
            largeAppIcons,
            note
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        return padded(stack)
    }

    private func makeAboutView() -> NSView {
        let icon = NSImageView()
        icon.image = NSImage(
            systemSymbolName: "rectangle.on.rectangle",
            accessibilityDescription: "HyperSwitch"
        )
        icon.contentTintColor = .controlAccentColor
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true

        let title = NSTextField(labelWithString: "HyperSwitch")
        title.font = .systemFont(ofSize: 22, weight: .bold)

        aboutVersion.font = .systemFont(ofSize: 12)
        aboutVersion.textColor = .secondaryLabelColor

        let copyright = NSTextField(labelWithString: "© 2024 Christian Baumgart · Independent reimplementation")
        copyright.font = .systemFont(ofSize: 11)
        copyright.textColor = .secondaryLabelColor

        let description = NSTextField(
            wrappingLabelWithString: "A maintained, independent HyperSwitch reimplementation for macOS 14 and later. The original HyperSwitch was created by Christian Baumgart. This build is MIT-licensed and does not include the original source code."
        )
        description.font = .systemFont(ofSize: 12)
        description.textColor = .secondaryLabelColor
        description.preferredMaxLayoutWidth = 560

        let homepage = NSButton(title: "Visit Homepage", target: self, action: #selector(openHomepage))
        let support = NSButton(title: "Support", target: self, action: #selector(openSupport))
        let restore = NSButton(title: "Restore Defaults", target: self, action: #selector(restoreDefaults))
        for button in [homepage, support, restore] {
            button.bezelStyle = .rounded
        }

        let buttonRow = NSStackView(views: [homepage, support, spacer(1), restore])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10

        let updateNote = NSTextField(
            wrappingLabelWithString: "Automatic update checks and anonymous usage statistics are not included in this local build."
        )
        updateNote.font = .systemFont(ofSize: 11)
        updateNote.textColor = .tertiaryLabelColor
        updateNote.preferredMaxLayoutWidth = 560

        let header = NSStackView(views: [icon, NSStackView(views: [title, aboutVersion])])
        header.orientation = .horizontal
        header.spacing = 16
        header.alignment = .centerY

        let stack = NSStackView(views: [
            header,
            copyright,
            description,
            spacer(12),
            buttonRow,
            updateNote
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        return padded(stack)
    }

    // MARK: - Load / actions

    private func loadValues() {
        isLoading = true
        defer { isLoading = false }

        let settings = AppSettings.shared
        runInBackground.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
        allWindowsEnabled.state = settings.allWindowsEnabled ? .on : .off
        allModifiersPopup.selectItem(at: modifierIndex(settings.allWindowsModifiers))
        currentAppEnabled.state = settings.currentAppEnabled ? .on : .off
        currentAppModifiersPopup.selectItem(at: modifierIndex(settings.currentAppModifiers))
        currentAppModifiersPopup.isEnabled = settings.currentAppEnabled
        delayField.stringValue = "\(settings.activationDelayMS)"
        delayField.isEnabled = true
        delayStepper.integerValue = settings.activationDelayMS
        screenPopup.selectItem(at: settings.screenChoice.rawValue)
        includeSpaces.state = settings.includeOffscreenWindows ? .on : .off
        includeScreens.state = settings.includeOtherScreens ? .on : .off
        shiftCyclesBackwards.state = settings.shiftCyclesBackwards ? .on : .off

        thumbnailSlider.doubleValue = settings.thumbnailSize
        thumbnailValueLabel.stringValue = "\(Int(settings.thumbnailSize)) pt"
        qualityPopup.selectItem(at: settings.thumbnailQuality.rawValue)
        hideAnimationPopup.selectItem(at: settings.hideAnimation.rawValue)
        showInDock.state = settings.showInDock ? .on : .off
        showInMenuBar.state = settings.showInMenuBar ? .on : .off
        themePopup.selectItem(at: settings.appearanceTheme.rawValue)
        largeAppIcons.state = settings.showLargeAppIcons ? .on : .off

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        aboutVersion.stringValue = "Version \(version)"
    }

    @objc private func generalChanged() {
        guard !isLoading else { return }
        let settings = AppSettings.shared
        settings.allWindowsEnabled = allWindowsEnabled.state == .on
        settings.allWindowsModifiers = modifierFlags(allModifiersPopup.indexOfSelectedItem)
        settings.currentAppEnabled = currentAppEnabled.state == .on
        settings.currentAppModifiers = modifierFlags(currentAppModifiersPopup.indexOfSelectedItem)
        currentAppModifiersPopup.isEnabled = settings.currentAppEnabled
        settings.screenChoice = ScreenChoice(rawValue: screenPopup.indexOfSelectedItem) ?? .active
        settings.includeOffscreenWindows = includeSpaces.state == .on
        settings.includeOtherScreens = includeScreens.state == .on
        settings.shiftCyclesBackwards = shiftCyclesBackwards.state == .on
        loadDelay()
    }

    @objc private func delayFieldChanged() {
        delayStepper.integerValue = Int(delayField.stringValue) ?? 60
        applyDelay()
    }

    @objc private func delayStepperChanged() {
        delayField.stringValue = "\(delayStepper.integerValue)"
        applyDelay()
    }

    private func applyDelay() {
        AppSettings.shared.activationDelayMS = delayStepper.integerValue
        delayField.stringValue = "\(AppSettings.shared.activationDelayMS)"
    }

    private func loadDelay() {
        delayField.stringValue = "\(AppSettings.shared.activationDelayMS)"
        delayStepper.integerValue = AppSettings.shared.activationDelayMS
    }

    @objc private func runInBackgroundChanged() {
        let enabled = runInBackground.state == .on
        AppDelegate.shared?.setLaunchAtLogin(enabled)
        runInBackground.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
    }

    @objc private func thumbnailSizeChanged() {
        guard !isLoading else { return }
        let value = thumbnailSlider.doubleValue
        thumbnailValueLabel.stringValue = "\(Int(value)) pt"
        AppSettings.shared.thumbnailSize = value
    }

    @objc private func appearanceChanged() {
        guard !isLoading else { return }
        let settings = AppSettings.shared
        settings.thumbnailQuality = ThumbnailQuality(rawValue: qualityPopup.indexOfSelectedItem) ?? .medium
        settings.hideAnimation = HideAnimation(rawValue: hideAnimationPopup.indexOfSelectedItem) ?? .none
        settings.showInDock = showInDock.state == .on
        settings.showInMenuBar = showInMenuBar.state == .on
        settings.appearanceTheme = AppearanceTheme(rawValue: themePopup.indexOfSelectedItem) ?? .system
        settings.showLargeAppIcons = largeAppIcons.state == .on
    }

    @objc private func openHomepage() {
        NSWorkspace.shared.open(URL(string: "https://github.com/kumiko42/new-hyperswitch")!)
    }

    @objc private func openSupport() {
        NSWorkspace.shared.open(URL(string: "https://github.com/kumiko42/new-hyperswitch/issues")!)
    }

    @objc private func restoreDefaults() {
        AppSettings.shared.resetToDefaults()
        loadValues()
    }

    @objc private func done() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.hide(nil)
    }

    // MARK: - Helpers

    private func modifierFlags(_ index: Int) -> UInt {
        switch index {
        case 1: return NSEvent.ModifierFlags.control.rawValue
        case 2: return NSEvent.ModifierFlags.option.rawValue
        default: return NSEvent.ModifierFlags.command.rawValue
        }
    }

    private func modifierIndex(_ flags: UInt) -> Int {
        if flags == NSEvent.ModifierFlags.control.rawValue { return 1 }
        if flags == NSEvent.ModifierFlags.option.rawValue { return 2 }
        return 0
    }

    private func sectionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func row(leading: NSView, trailing: NSView) -> NSStackView {
        if let button = leading as? NSButton {
            button.alignment = .left
        }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let stack = NSStackView(views: [leading, trailing, spacer])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        leading.setContentHuggingPriority(.required, for: .horizontal)
        leading.widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true
        trailing.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        return stack
    }

    private func disabledNumberRow(_ prefix: String, value: String, suffix: String) -> NSStackView {
        let field = NSTextField(string: value)
        field.isEnabled = false
        field.alignment = .right
        field.widthAnchor.constraint(equalToConstant: 60).isActive = true
        let lead = prefix.isEmpty ? NSView() : NSTextField(labelWithString: prefix)
        let row = row(leading: lead, trailing: NSStackView(views: [field, NSTextField(labelWithString: suffix)]))
        return row
    }

    private func spacer(_ height: CGFloat) -> NSView {
        let view = NSView()
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        return view
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: 560).isActive = true
        return box
    }

    private func padded(_ view: NSView) -> NSView {
        let container = FlippedView()
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            view.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            view.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -12)
        ])
        return container
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
