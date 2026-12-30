import AppKit

@MainActor
final class AboutPreferencesPane: PreferencesContentController {
    static var descriptionText: String {
        tr("A fast window switcher for macOS — an independent, MIT-licensed reimplementation inspired by HyperSwitch by Christian Baumgart. It does not contain any original HyperSwitch code.")
    }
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
        let versionLabel = NSTextField(labelWithString: tr("Version %@ (build %@)", version, build))
        versionLabel.textColor = .secondaryLabelColor
        let updates = button(tr("Check for Updates…")) { ProjectPage.latestRelease.open() }
        let header = horizontal([icon, vertical([name, versionLabel], spacing: 5), NSView(), updates], spacing: 18)
        install([
            header, hint(Self.descriptionText),
            hint(tr("NeoHyperSwitch never goes online by itself. “Check for Updates…” opens the download page in your browser, where you can compare the version number.")),
            separator(),
            horizontal([
                button("GitHub") { ProjectPage.home.open() },
                button(tr("Report an Issue")) { ProjectPage.issues.open() },
                NSView(),
                button(tr("Restore Defaults…")) { [weak self] in self?.restoreDefaults() }
            ])
        ])
    }

    override func reloadValues() {
        super.reloadValues()
        icon.image = NSApp.applicationIconImage
    }

    private func restoreDefaults() {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = tr("Restore default preferences?")
        alert.informativeText = tr("This resets the language, shortcuts, window order and filters, and appearance. Your macOS permissions and launch-at-login setting stay as they are.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: tr("Restore Defaults"))
        alert.addButton(withTitle: tr("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            AppSettings.shared.resetToDefaults()
            self?.reloadValues()
        }
    }
}
