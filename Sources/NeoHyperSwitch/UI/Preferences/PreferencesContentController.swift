import AppKit

/// Owns target/action bindings so each control writes only its own setting.
@MainActor
class PreferencesContentController: NSViewController {
    let settings = AppSettings.shared
    private var bindings: [PreferenceAction] = []
    private var reloaders: [() -> Void] = []
    let contentWidth: CGFloat = 550

    override func loadView() {
        view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
    }

    func install(_ children: [NSView], spacing: CGFloat = 18) {
        let stack = vertical(children, spacing: spacing)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -24)
        ])
    }

    func measureContent() {
        view.layoutSubtreeIfNeeded()
        preferredContentSize = NSSize(width: contentWidth, height: ceil(view.fittingSize.height))
    }

    func reloadValues() { reloaders.forEach { $0() } }

    func onReload(_ reload: @escaping () -> Void) { reloaders.append(reload) }

    func bind(_ control: NSControl, _ action: @escaping () -> Void) {
        let binding = PreferenceAction(action)
        bindings.append(binding)
        control.target = binding
        control.action = #selector(PreferenceAction.invokeBinding)
    }

    func checkbox(_ title: String, key: ReferenceWritableKeyPath<AppSettings, Bool>) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        bind(button) { [weak self, weak button] in
            guard let self, let button else { return }
            self.settings[keyPath: key] = button.state == .on
        }
        onReload { [weak self, weak button] in
            guard let self else { return }
            button?.state = self.settings[keyPath: key] ? .on : .off
        }
        return button
    }

    func popup(_ titles: [String], read: @escaping () -> Int, write: @escaping (Int) -> Void) -> NSPopUpButton {
        let popup = NSPopUpButton()
        popup.addItems(withTitles: titles)
        bind(popup) { [weak popup] in
            guard let popup else { return }
            write(popup.indexOfSelectedItem)
        }
        onReload { [weak popup] in popup?.selectItem(at: read()) }
        return popup
    }

    func hint(_ text: String, width: CGFloat = 502) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: 11)
        field.textColor = .secondaryLabelColor
        field.preferredMaxLayoutWidth = width
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        return field
    }

    func section(_ title: String, views: [NSView]) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        return vertical([label] + views, spacing: 10)
    }

    func separator() -> NSView {
        let line = NSBox()
        line.boxType = .separator
        return line
    }

    func grid(_ rows: [(String, NSView)]) -> NSGridView {
        let grid = NSGridView(views: rows.map { text, control in
            let label = NSTextField(labelWithString: text)
            label.alignment = .right
            return [label, control]
        })
        grid.columnSpacing = 12
        grid.rowSpacing = 12
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        grid.rowAlignment = .firstBaseline
        return grid
    }

    func horizontal(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = spacing
        return stack
    }

    func vertical(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        for child in views {
            child.translatesAutoresizingMaskIntoConstraints = false
            child.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    func button(_ title: String, action: @escaping () -> Void) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.bezelStyle = .rounded
        bind(button, action)
        return button
    }
}

@MainActor
private final class PreferenceAction: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func invokeBinding() { action() }
}
