import AppKit

@MainActor
final class WindowFiltersWindowController: NSWindowController, NSWindowDelegate {
    private let textView = NSTextView()

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Window Filters"
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
        buildContent()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        textView.string = AppSettings.shared.excludedBundleIDsText
        NSApp.activate()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Excluded applications")
        title.font = .systemFont(ofSize: 13, weight: .semibold)

        let hint = NSTextField(
            wrappingLabelWithString: "Enter bundle identifiers, one per line. Windows belonging to these applications are removed from the switcher. You can also use commas or spaces as separators."
        )
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.frame = NSRect(x: 0, y: 0, width: 460, height: 200)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 6, height: 6)
        scrollView.documentView = textView

        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        let save = NSButton(title: "Save", target: self, action: #selector(save))
        cancel.bezelStyle = .rounded
        save.bezelStyle = .rounded
        save.keyEquivalent = "\r"

        let buttonRow = NSStackView(views: [NSView(), cancel, save])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 8
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(title)
        contentView.addSubview(hint)
        contentView.addSubview(scrollView)
        contentView.addSubview(buttonRow)

        title.translatesAutoresizingMaskIntoConstraints = false
        hint.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            title.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),

            hint.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            hint.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            hint.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 6),

            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            scrollView.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 10),
            scrollView.bottomAnchor.constraint(equalTo: buttonRow.topAnchor, constant: -12),

            buttonRow.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            buttonRow.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            buttonRow.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
            buttonRow.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    @objc private func save() {
        AppSettings.shared.excludedBundleIDsText = textView.string
        window?.close()
    }

    @objc private func cancel() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.hide(nil)
    }
}
