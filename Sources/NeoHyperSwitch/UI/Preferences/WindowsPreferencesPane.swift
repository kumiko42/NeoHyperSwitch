import AppKit
import UniformTypeIdentifiers

@MainActor
final class WindowsPreferencesPane: PreferencesContentController, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    private let table = NSTableView()
    private var bundleIDs: [String] = []
    private var removeButton: NSButton!
    private let emptyLabel = NSTextField(labelWithString: tr("No excluded apps"))

    override func loadView() {
        super.loadView()
        let appColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("application"))
        appColumn.title = tr("Application")
        appColumn.width = 185
        let idColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("bundleID"))
        idColumn.title = tr("Bundle identifier (editable)")
        idColumn.width = 293
        table.addTableColumn(appColumn)
        table.addTableColumn(idColumn)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.rowHeight = 34
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = true
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel(tr("Excluded applications"))
        let scroll = NSScrollView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.documentView = table
        let tableContainer = NSView()
        tableContainer.heightAnchor.constraint(equalToConstant: 164).isActive = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        tableContainer.addSubview(scroll)
        emptyLabel.font = .systemFont(ofSize: 11)
        emptyLabel.textColor = .secondaryLabelColor
        // Keep the empty-state message in the table's scroll area, without changing pane height.
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        tableContainer.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: tableContainer.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: tableContainer.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: tableContainer.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: tableContainer.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: tableContainer.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: tableContainer.centerYAnchor)
        ])
        let add = button("+") { [weak self] in self?.chooseApp() }
        add.setAccessibilityLabel(tr("Add excluded application"))
        add.toolTip = tr("Choose an app to exclude")
        removeButton = button("−") { [weak self] in self?.removeSelectedApps() }
        removeButton.setAccessibilityLabel(tr("Remove selected excluded applications"))
        removeButton.toolTip = tr("Remove selected apps from exclusions")
        let buttons = horizontal([add, removeButton, NSView()], spacing: 4)
        let sortMode = popup(
            WindowSortMode.allCases.map(\.title),
            read: { AppSettings.shared.windowSortMode.rawValue },
            write: { AppSettings.shared.windowSortMode = WindowSortMode(rawValue: $0) ?? .recentWindows }
        )
        sortMode.setAccessibilityLabel(tr("Window order"))
        install([
            section(tr("Window order"), views: [
                grid([(tr("List windows by:"), sortMode)]),
                hint(tr("“Most recent window” treats every window on its own. “App (grouped)” keeps each app’s windows next to each other. Either way, a quick ⌘Tab returns to the window you used last."))
            ]), separator(),
            section(tr("Window filters"), views: [
                checkbox(tr("Include minimized windows"), key: \.includeMinimizedWindows),
                checkbox(tr("Include windows from other Spaces and hidden apps"), key: \.includeOffscreenWindows),
                checkbox(tr("Include windows from other displays"), key: \.includeOtherScreens),
                checkbox(tr("Include all windows that Mission Control shows"), key: \.includeAllWindows),
                hint(tr("Also lists windows of menu-bar and background apps, titled dialogs and floating panels, and NeoHyperSwitch’s own windows.")),
                checkbox(tr("Hide transparent overlay windows"), key: \.hideOverlayWindows),
                hint(tr("Some background tools cover the screen with an invisible window that clicks pass through."))
            ]), separator(),
            section(tr("Excluded apps"), views: [tableContainer, buttons,
                hint(tr("Add an app with +, or edit a bundle identifier directly. Windows of these apps stay out of the switcher."))])
        ])
    }

    override func reloadValues() {
        super.reloadValues()
        let selectedIDs = Set(table.selectedRowIndexes.compactMap { bundleIDs.indices.contains($0) ? bundleIDs[$0] : nil })
        bundleIDs = settings.excludedBundleIDs.sorted()
        table.reloadData()
        table.selectRowIndexes(IndexSet(bundleIDs.indices.filter { selectedIDs.contains(bundleIDs[$0]) }), byExtendingSelection: false)
        emptyLabel.isHidden = !bundleIDs.isEmpty
        removeButton.isEnabled = !table.selectedRowIndexes.isEmpty
    }

    func numberOfRows(in tableView: NSTableView) -> Int { bundleIDs.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = bundleIDs[row]
        if tableColumn?.identifier.rawValue == "bundleID" {
            let field = NSTextField(string: id)
            field.isBordered = false
            field.backgroundColor = .clear
            field.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            field.identifier = NSUserInterfaceItemIdentifier(id)
            field.delegate = self
            field.setAccessibilityLabel(tr("Excluded bundle identifier"))
            return field
        }
        let cell = NSTableCellView()
        let image = NSImageView()
        let label = NSTextField(labelWithString: id)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            image.image = NSWorkspace.shared.icon(forFile: url.path)
            label.stringValue = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        } else {
            image.image = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
        }
        label.lineBreakMode = .byTruncatingTail
        label.font = .systemFont(ofSize: 12)
        let rowView = horizontal([image, label], spacing: 7)
        rowView.translatesAutoresizingMaskIntoConstraints = false
        image.widthAnchor.constraint(equalToConstant: 24).isActive = true
        image.heightAnchor.constraint(equalToConstant: 24).isActive = true
        cell.addSubview(rowView)
        NSLayoutConstraint.activate([
            rowView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            rowView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            rowView.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        removeButton?.isEnabled = !table.selectedRowIndexes.isEmpty
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField, let previous = field.identifier?.rawValue else { return }
        let replacement = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !replacement.isEmpty, !replacement.contains(where: { $0.isWhitespace || $0 == "," || $0 == ";" }) else {
            field.stringValue = previous
            return
        }
        var ids = settings.excludedBundleIDs
        ids.remove(previous)
        ids.insert(replacement)
        save(ids)
    }

    private func chooseApp() {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.title = tr("Exclude Applications")
        panel.prompt = tr("Exclude")
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self else { return }
            var ids = self.settings.excludedBundleIDs
            for url in panel.urls {
                if let id = Bundle(url: url)?.bundleIdentifier { ids.insert(id) }
            }
            self.save(ids)
        }
    }

    private func removeSelectedApps() {
        var ids = settings.excludedBundleIDs
        for row in table.selectedRowIndexes where bundleIDs.indices.contains(row) { ids.remove(bundleIDs[row]) }
        save(ids)
    }

    private func save(_ ids: Set<String>) {
        settings.excludedBundleIDs = ids
        // The exclusion setter currently doesn't emit changedNotification itself.
        NotificationCenter.default.post(name: AppSettings.changedNotification, object: nil)
        reloadValues()
    }
}
