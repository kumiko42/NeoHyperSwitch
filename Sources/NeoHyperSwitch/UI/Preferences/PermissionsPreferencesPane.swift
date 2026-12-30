import AppKit

@MainActor
final class PermissionsPreferencesPane: PreferencesContentController {
    private var statuses: [(NSTextField, () -> Bool)] = []

    override func loadView() {
        super.loadView()
        install([
            permission(tr("Accessibility"), purpose: tr("Required to intercept shortcuts and activate windows."),
                       granted: { Permissions.accessibility }) {
                Permissions.requestAccessibility()
                Permissions.open(.accessibility)
            },
            separator(),
            permission(tr("Screen Recording"), purpose: tr("Required to show window previews."),
                       granted: { Permissions.screenRecording }) {
                Permissions.requestScreenRecording()
                Permissions.open(.screenRecording)
            },
            separator(),
            permission(tr("Input Monitoring"), purpose: tr("Optional access for receiving global keyboard events."),
                       granted: { Permissions.inputMonitoring }) {
                Permissions.requestInputMonitoring()
                Permissions.open(.inputMonitoring)
            },
            separator(),
            horizontal([hint(tr("Statuses refresh when you return to this window."), width: 380),
                        button(tr("Recheck")) { [weak self] in
                            AppDelegate.shared?.recheckPermissions()
                            self?.reloadValues()
                        }])
        ])
    }

    private func permission(_ name: String, purpose: String, granted: @escaping () -> Bool,
                            open: @escaping () -> Void) -> NSView {
        let title = NSTextField(labelWithString: name)
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        let status = NSTextField(labelWithString: tr("Not Granted"))
        status.font = .systemFont(ofSize: 11, weight: .medium)
        status.setContentHuggingPriority(.required, for: .horizontal)
        statuses.append((status, granted))
        let heading = horizontal([title, NSView(), status, button(tr("Open Settings…"), action: open)])
        return vertical([heading, hint(purpose)], spacing: 5)
    }

    override func reloadValues() {
        super.reloadValues()
        for (label, granted) in statuses {
            let allowed = granted()
            label.stringValue = allowed ? tr("Granted") : tr("Not Granted")
            label.textColor = allowed ? .systemGreen : .systemRed
        }
    }
}
