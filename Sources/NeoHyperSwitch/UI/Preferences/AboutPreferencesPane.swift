import AppKit

@MainActor
final class AboutPreferencesPane: PreferencesContentController {
    static let descriptionText = "A fast window switcher for macOS — an independent, MIT-licensed reimplementation inspired by HyperSwitch by Christian Baumgart. It does not contain any original HyperSwitch code."
    private let icon = NSImageView()

    override func loadView() {
        super.loadView()
        icon.image = NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityLabel("NeoHyperSwitch")
        icon.widthAnchor.constraint(equalToConstant: 96).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 96).isActive = true
        let name = NSTextField(labelWithString: "NeoHyperSwitch")
        name.font = .systemFont(ofSize: 24, weight: .semibold)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        let versionLabel = NSTextField(labelWithString: "Version \(version) (build \(build))")
        versionLabel.textColor = .secondaryLabelColor
        let header = horizontal([icon, vertical([name, versionLabel], spacing: 5), NSView()], spacing: 18)
        install([
            header, hint(Self.descriptionText), separator(),
            horizontal([
                button("GitHub") { Self.open("https://github.com/kumiko42/new-hyperswitch") },
                button("Report an Issue") { Self.open("https://github.com/kumiko42/new-hyperswitch/issues") },
                NSView(),
                button("Restore Defaults…") { [weak self] in self?.restoreDefaults() }
            ])
        ])
    }

    override func reloadValues() {
        super.reloadValues()
        icon.image = NSApp.applicationIconImage
    }

    private static func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }

    private func restoreDefaults() {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "Restore default preferences?"
        alert.informativeText = "This resets shortcuts, window filters, appearance and application order. Your macOS permissions and launch-at-login setting stay as they are."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Restore Defaults")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            AppSettings.shared.resetToDefaults()
            self?.reloadValues()
        }
    }
}
