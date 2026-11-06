import AppKit

@MainActor
final class PermissionsPreferencesPane: PreferencesContentController {
    private var statuses: [(NSTextField, () -> Bool)] = []

    override func loadView() {
        super.loadView()
        install([
            permission("Accessibility", purpose: "Required to intercept shortcuts and activate windows.",
                       granted: { Permissions.accessibility }) {
                Permissions.requestAccessibility()
                Permissions.open(.accessibility)
            },
            separator(),
            permission("Screen Recording", purpose: "Required to show window previews.",
                       granted: { Permissions.screenRecording }) {
                Permissions.requestScreenRecording()
                Permissions.open(.screenRecording)
            },
            separator(),
            permission("Input Monitoring", purpose: "Optional access for receiving global keyboard events.",
                       granted: { Permissions.inputMonitoring }) {
                Permissions.requestInputMonitoring()
                Permissions.open(.inputMonitoring)
            },
            separator(),
            horizontal([hint("Statuses refresh when you return to this window.", width: 380),
                        button("Recheck") { [weak self] in
                            AppDelegate.shared?.recheckPermissions()
                            self?.reloadValues()
                        }])
        ])
    }

    private func permission(_ name: String, purpose: String, granted: @escaping () -> Bool,
                            open: @escaping () -> Void) -> NSView {
        let title = NSTextField(labelWithString: name)
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        let status = NSTextField(labelWithString: "Not Granted")
        status.font = .systemFont(ofSize: 11, weight: .medium)
        status.setContentHuggingPriority(.required, for: .horizontal)
        statuses.append((status, granted))
        let heading = horizontal([title, NSView(), status, button("Open Settings…", action: open)])
        return vertical([heading, hint(purpose)], spacing: 5)
    }

    override func reloadValues() {
        super.reloadValues()
        for (label, granted) in statuses {
            let allowed = granted()
            label.stringValue = allowed ? "Granted" : "Not Granted"
            label.textColor = allowed ? .systemGreen : .systemRed
        }
    }
}
