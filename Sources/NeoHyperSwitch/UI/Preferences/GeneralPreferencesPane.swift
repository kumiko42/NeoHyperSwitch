import AppKit

@MainActor
final class GeneralPreferencesPane: PreferencesContentController, NSTextFieldDelegate {
    private let delayField = NSTextField(string: "")
    private let delayStepper = NSStepper()

    override func loadView() {
        super.loadView()
        let login = NSButton(checkboxWithTitle: "Launch NeoHyperSwitch at login", target: nil, action: nil)
        bind(login) { [weak login] in
            AppDelegate.shared?.setLaunchAtLogin(login?.state == .on)
            login?.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off
        }
        onReload { [weak login] in login?.state = AppDelegate.shared?.launchAtLogin == true ? .on : .off }

        let all = shortcut(enabled: \.allWindowsEnabled, modifiers: \.allWindowsModifiers, suffix: "+ Tab")
        let current = shortcut(enabled: \.currentAppEnabled, modifiers: \.currentAppModifiers,
                               suffix: "+ ` (key above Tab)")
        delayField.alignment = .right
        delayField.widthAnchor.constraint(equalToConstant: 62).isActive = true
        delayField.delegate = self
        delayField.setAccessibilityLabel("Show switcher delay in milliseconds")
        bind(delayField) { [weak self] in self?.saveDelay() }
        delayStepper.minValue = 0
        delayStepper.maxValue = 1000
        delayStepper.increment = 10
        delayStepper.valueWraps = false
        delayStepper.setAccessibilityLabel("Show switcher delay")
        bind(delayStepper) { [weak self] in
            guard let self else { return }
            self.settings.showDelayMS = self.delayStepper.integerValue
            self.reloadDelay()
        }
        onReload { [weak self] in self?.reloadDelay() }
        let screen = popup(ScreenChoice.allCases.map(\.title),
                           read: { AppSettings.shared.screenChoice.rawValue },
                           write: { AppSettings.shared.screenChoice = ScreenChoice(rawValue: $0) ?? .active })
        let shortcuts = grid([
            ("All windows:", all), ("Current app’s windows:", current),
            ("Show switcher after:", horizontal([delayField, delayStepper, NSTextField(labelWithString: "ms")])),
            ("Show on:", screen)
        ])
        install([
            login, separator(),
            section("Shortcuts", views: [shortcuts,
                hint("A quick ⌘Tab tap switches to the previous window immediately without drawing the switcher. Hold ⌘ longer than this to see all windows."),
                checkbox("Press Shift to cycle backwards", key: \.shiftCyclesBackwards)]),
            separator(),
            section("App visibility", views: [
                checkbox("Show icon in menu bar", key: \.showInMenuBar),
                checkbox("Show icon in Dock", key: \.showInDock),
                hint("When the menu-bar icon is hidden, open NeoHyperSwitch again (Finder, Spotlight or Launchpad) to show this window.")
            ])
        ])
    }

    private func shortcut(enabled: ReferenceWritableKeyPath<AppSettings, Bool>,
                          modifiers: ReferenceWritableKeyPath<AppSettings, UInt>, suffix: String) -> NSView {
        let check = checkbox("", key: enabled)
        check.setAccessibilityLabel(enabled == \.allWindowsEnabled ? "Enable all windows shortcut" : "Enable current app shortcut")
        let flags = [NSEvent.ModifierFlags.command.rawValue, NSEvent.ModifierFlags.control.rawValue,
                     NSEvent.ModifierFlags.option.rawValue]
        let popup = popup(["⌘ Command", "⌃ Control", "⌥ Option"],
                          read: { flags.firstIndex(of: AppSettings.shared[keyPath: modifiers]) ?? 0 },
                          write: { AppSettings.shared[keyPath: modifiers] = flags[$0] })
        popup.setAccessibilityLabel(enabled == \.allWindowsEnabled ? "All windows modifier" : "Current app modifier")
        onReload { [weak popup] in popup?.isEnabled = AppSettings.shared[keyPath: enabled] }
        return horizontal([check, popup, NSTextField(labelWithString: suffix)], spacing: 6)
    }

    private func reloadDelay() {
        delayField.stringValue = String(settings.showDelayMS)
        delayStepper.integerValue = settings.showDelayMS
    }

    private func saveDelay() {
        if let value = Int(delayField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
            settings.showDelayMS = value
        }
        reloadDelay()
    }

    func controlTextDidEndEditing(_ obj: Notification) { saveDelay() }
}
