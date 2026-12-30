import AppKit

enum PreferencesPane: String, CaseIterable {
    case general, windows, appearance, permissions, about

    @MainActor var title: String {
        switch self {
        case .general: return tr("General")
        case .windows: return tr("Windows")
        case .appearance: return tr("Appearance")
        case .permissions: return tr("Permissions")
        case .about: return tr("About")
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .windows: return "macwindow.on.rectangle"
        case .appearance: return "paintbrush"
        case .permissions: return "lock.shield"
        case .about: return "info.circle"
        }
    }
}

@MainActor
final class PreferencesWindowController: NSWindowController {
    private let tabs = PreferencesTabController()
    private var panes: [PreferencesContentController] = []

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 550, height: 400),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        super.init(window: window)
        tabs.tabStyle = .toolbar
        tabs.transitionOptions = []
        loadPanes()
        window.contentViewController = tabs
        selectSavedPane()
        resizeToSelectedPane(animated: false)
        window.center()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: AppSettings.changedNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey),
                                               name: NSWindow.didBecomeKeyNotification, object: window)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { NotificationCenter.default.removeObserver(self) }

    private func loadPanes() {
        tabs.onSelection = nil
        tabs.tabViewItems.forEach(tabs.removeTabViewItem)
        panes = [GeneralPreferencesPane(), WindowsPreferencesPane(), AppearancePreferencesPane(),
                 PermissionsPreferencesPane(), AboutPreferencesPane()]
        for (kind, pane) in zip(PreferencesPane.allCases, panes) {
            pane.title = kind.title
            pane.loadViewIfNeeded()
            pane.measureContent()
            let item = NSTabViewItem(viewController: pane)
            item.identifier = kind.rawValue
            item.label = kind.title
            item.image = NSImage(systemSymbolName: kind.symbol, accessibilityDescription: kind.title)
            tabs.addTabViewItem(item)
        }
        tabs.onSelection = { [weak self] in self?.selectionChanged() }
    }

    /// Starts over with new panes, for a change of the interface language.
    func rebuild() {
        window?.endEditing(for: nil)
        loadPanes()
        selectSavedPane()
        reloadPanes()
        resizeToSelectedPane(animated: false)
    }

    func show() {
        selectSavedPane()
        present()
    }

    func show(pane: PreferencesPane) {
        tabs.selectedTabViewItemIndex = PreferencesPane.allCases.firstIndex(of: pane) ?? 0
        present()
    }

    private func present() {
        window?.endEditing(for: nil)
        reloadPanes()
        resizeToSelectedPane(animated: window?.isVisible == true)
        WindowPresenter.bringToFront(window)
    }

    private func selectSavedPane() {
        let saved = UserDefaults.standard.string(forKey: "preferencesSelectedPane") ?? "general"
        tabs.selectedTabViewItemIndex = PreferencesPane.allCases.firstIndex(where: { $0.rawValue == saved }) ?? 0
    }

    private func selectionChanged() {
        let index = tabs.selectedTabViewItemIndex
        guard panes.indices.contains(index) else { return }
        UserDefaults.standard.set(PreferencesPane.allCases[index].rawValue, forKey: "preferencesSelectedPane")
        panes[index].reloadValues()
        resizeToSelectedPane(animated: window?.isVisible == true)
    }

    private func resizeToSelectedPane(animated: Bool) {
        guard let window, panes.indices.contains(tabs.selectedTabViewItemIndex) else { return }
        let pane = panes[tabs.selectedTabViewItemIndex]
        pane.measureContent()
        window.title = pane.title ?? ""
        let size = pane.preferredContentSize
        tabs.preferredContentSize = size
        // contentLayoutRect excludes the toolbar; preserve the top edge as panes change.
        let chromeHeight = window.frame.height - window.contentLayoutRect.height
        var frame = window.frame
        let height = size.height + chromeHeight
        frame.origin.y += frame.height - height
        frame.size = NSSize(width: size.width, height: height)
        window.setFrame(frame, display: true, animate: animated)
    }

    private func reloadPanes() {
        panes.forEach { $0.reloadValues() }
    }

    @objc private func settingsChanged() {
        guard window?.isVisible == true else { return }
        reloadPanes()
    }

    @objc private func windowBecameKey() { reloadPanes() }
}

@MainActor
private final class PreferencesTabController: NSTabViewController {
    var onSelection: (() -> Void)?

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        onSelection?()
    }
}
