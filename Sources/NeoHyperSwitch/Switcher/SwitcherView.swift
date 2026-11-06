import AppKit

/// A compact, floating window strip modelled after the original HyperSwitch:
/// one row of window previews, each with a centred title underneath, inside a
/// dark translucent rounded bar. There is no full-screen dimming layer, no
/// persistent search field and no footer.
@MainActor
final class SwitcherView: NSView {
    var onSelect: ((Int) -> Void)?
    var onActivate: ((Int) -> Void)?
    var onCancel: (() -> Void)?
    var iconProvider: ((WindowInfo) -> NSImage)?

    private(set) var pageStep = 1

    private let backdrop = ClickView()
    private let bar = BarView()
    private var cards: [WindowCardView] = []
    private var windows: [WindowInfo] = []
    private var images: [CGWindowID: NSImage] = [:]
    private var selectedIndex = 0
    private var visibleStart = 0
    private var visibleCount = 0

    private var hoverGateLocation = NSPoint.zero
    private var hoverSelectionEnabled = false
    private var hoverGateTimer: Timer?
    private var lastPointerLocation = NSPoint(x: -1_000_000, y: -1_000_000)
    private var lastHoveredIndex = -1

    // Geometry tuned to match the original 0.3.x switcher at a 1470-point
    // wide display: seven items fit inside a ~1376-point bar.
    private var itemWidth: CGFloat = 176
    private let itemGap: CGFloat = 14
    private let barPaddingX: CGFloat = 30
    private let barPaddingY: CGFloat = 24
    private var itemHeight: CGFloat { itemWidth * 0.886 }
    var largeAppIcons = false
    var appIconBadge: AppIconBadge = .medium
    private var isDarkTheme = true

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = NSColor.clear.cgColor
        backdrop.onClick = { [weak self] in self?.onCancel?() }
        addSubview(backdrop)

        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor(calibratedWhite: 0.09, alpha: 0.93).cgColor
        bar.layer?.cornerRadius = 12
        bar.layer?.borderWidth = 1
        bar.layer?.borderColor = NSColor.white.withAlphaComponent(0.03).cgColor
        bar.layer?.shadowColor = NSColor.black.cgColor
        bar.layer?.shadowOpacity = 0.42
        bar.layer?.shadowRadius = 24
        bar.layer?.shadowOffset = CGSize(width: 0, height: -8)
        addSubview(bar)

        // Build the reusable item views during app launch, not while the user
        // is waiting for ⌘Tab to appear.
        ensureCardCount(8)
        for card in cards {
            card.isHidden = true
        }
    }

    func update(
        windows: [WindowInfo],
        selectedIndex: Int,
        images: [CGWindowID: NSImage]
    ) {
        self.windows = windows
        self.selectedIndex = selectedIndex
        self.images = images
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    /// Reset the hover gate at the start of every switcher session. The panel
    /// opens under the pointer; without this the window under the cursor would
    /// immediately steal the keyboard's initial selection.
    func beginSession() {
        hoverGateLocation = NSEvent.mouseLocation
        hoverSelectionEnabled = false
        lastPointerLocation = NSPoint(x: -1_000_000, y: -1_000_000)
        lastHoveredIndex = -1
        visibleStart = 0
        hoverGateTimer?.invalidate()

        // Mouse-moved events are not reliably delivered to an inactive
        // non-activating panel, so poll the global pointer position. This also
        // prevents the stationary pointer from stealing the initial keyboard
        // selection.
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkHoverGate()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverGateTimer = timer
    }

    func endSession() {
        hoverGateTimer?.invalidate()
        hoverGateTimer = nil
        hoverSelectionEnabled = false
        lastPointerLocation = NSPoint(x: -1_000_000, y: -1_000_000)
        lastHoveredIndex = -1
        visibleStart = 0
        images.removeAll(keepingCapacity: false)
        windows.removeAll(keepingCapacity: false)
        for card in cards {
            card.isHidden = true
            card.setThumbnail(nil)
        }
    }

    private func checkHoverGate() {
        let screenPointer = NSEvent.mouseLocation
        if !hoverSelectionEnabled {
            let dx = screenPointer.x - hoverGateLocation.x
            let dy = screenPointer.y - hoverGateLocation.y
            guard dx * dx + dy * dy > 256 else { return }
            hoverSelectionEnabled = true
        }

        guard let window else { return }
        let windowPoint = window.convertPoint(fromScreen: screenPointer)
        let localPointer = convert(windowPoint, from: nil)
        guard localPointer != lastPointerLocation else { return }
        lastPointerLocation = localPointer

        var hoveredIndex = -1
        for card in cards where !card.isHidden {
            let frameInView = card.convert(card.bounds, to: self)
            if frameInView.contains(localPointer) {
                hoveredIndex = card.index
                break
            }
        }
        guard hoveredIndex != lastHoveredIndex else { return }
        lastHoveredIndex = hoveredIndex
        if hoveredIndex >= 0 {
            onSelect?(hoveredIndex)
        }
    }

    func select(index: Int) {
        guard !windows.isEmpty else { return }
        selectedIndex = max(0, min(index, windows.count - 1))
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    /// Keyboard navigation must not be immediately overridden by a stationary
    /// pointer. Re-arm the hover gate so only a real mouse movement can take
    /// selection back.
    func selectFromKeyboard(index: Int) {
        rearmHoverGate()
        select(index: index)
    }

    /// Only a pointer movement that starts after this call can change the
    /// selection. Called when a session starts, when the delayed panel is
    /// revealed, and after keyboard navigation.
    func rearmHoverGate() {
        hoverGateLocation = NSEvent.mouseLocation
        hoverSelectionEnabled = false
        lastPointerLocation = NSPoint(x: -1_000_000, y: -1_000_000)
        lastHoveredIndex = -1
    }

    func setItemWidth(_ width: CGFloat) {
        let clamped = min(240, max(120, width))
        guard abs(clamped - itemWidth) > 0.5 else { return }
        itemWidth = clamped
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    func setTheme(_ theme: AppearanceTheme) {
        let dark: Bool
        switch theme {
        case .dark:
            dark = true
        case .light:
            dark = false
        case .system:
            let match = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            dark = match == .darkAqua
        }
        isDarkTheme = dark
        bar.layer?.backgroundColor = dark
            ? NSColor(calibratedWhite: 0.09, alpha: 0.93).cgColor
            : NSColor(calibratedWhite: 0.93, alpha: 0.92).cgColor
        bar.layer?.borderColor = dark
            ? NSColor.white.withAlphaComponent(0.03).cgColor
            : NSColor.black.withAlphaComponent(0.08).cgColor
        for card in cards {
            card.applyTheme(isDark: dark)
        }
    }

    func setImage(_ image: NSImage, for windowID: CGWindowID) {
        images[windowID] = image
        for card in cards where card.windowID == windowID && !card.isHidden {
            card.setThumbnail(image)
        }
    }

    /// Called immediately before a Command-release commit so a mouse movement
    /// that happened after the last 40 ms poll is not lost.
    func reconcileHoverSelection() {
        checkHoverGate()
    }

    override func layout() {
        super.layout()

        backdrop.frame = bounds
        guard bounds.width > 240, bounds.height > 160, !windows.isEmpty else {
            bar.isHidden = true
            for card in cards { card.isHidden = true }
            return
        }
        bar.isHidden = false

        let outerMargin: CGFloat = 40
        let maxVisible = max(
            1,
            Int((bounds.width - outerMargin * 2 - barPaddingX * 2 + itemGap) / (itemWidth + itemGap))
        )
        visibleCount = max(1, min(windows.count, maxVisible))
        pageStep = visibleCount

        if selectedIndex < visibleStart {
            visibleStart = selectedIndex
        }
        if selectedIndex >= visibleStart + visibleCount {
            visibleStart = selectedIndex - visibleCount + 1
        }
        visibleStart = max(0, min(visibleStart, max(0, windows.count - visibleCount)))

        let barWidth = CGFloat(visibleCount) * itemWidth
            + CGFloat(max(0, visibleCount - 1)) * itemGap
            + barPaddingX * 2
        let barHeight = itemHeight + barPaddingY * 2
        let barX = (bounds.width - barWidth) / 2
        // Sit just above the exact vertical centre. The original bar was
        // slightly below centre, but the compact strip reads better a little
        // higher and keeps the current window visible underneath.
        let preferredY = bounds.midY - barHeight / 2 - 8
        let barY = min(max(8, preferredY), bounds.height - barHeight - 8)
        bar.frame = NSRect(x: barX, y: barY, width: barWidth, height: barHeight)

        ensureCardCount(visibleCount)

        for (slot, card) in cards.enumerated() {
            guard slot < visibleCount else {
                card.isHidden = true
                continue
            }
            let globalIndex = visibleStart + slot
            guard globalIndex < windows.count else {
                card.isHidden = true
                continue
            }

            card.isHidden = false
            card.largeAppIcons = largeAppIcons
            card.appIconBadge = appIconBadge
            card.applyTheme(isDark: isDarkTheme)
            card.frame = NSRect(
                x: barPaddingX + CGFloat(slot) * (itemWidth + itemGap),
                y: barPaddingY,
                width: itemWidth,
                height: itemHeight
            )

            let window = windows[globalIndex]
            let icon = iconProvider?(window)
                ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
                ?? NSImage()
            card.configure(
                index: globalIndex,
                window: window,
                image: images[window.id],
                appIconImage: icon,
                selected: globalIndex == selectedIndex
            )
            card.onActivate = { [weak self] index in
                self?.onActivate?(index)
            }
            card.layoutSubtreeIfNeeded()
        }
    }

    private func ensureCardCount(_ count: Int) {
        while cards.count < count {
            let card = WindowCardView(frame: .zero)
            bar.addSubview(card)
            cards.append(card)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        guard !windows.isEmpty, windows.count > visibleCount, visibleCount > 0 else { return }
        let delta = abs(event.scrollingDeltaX) >= abs(event.scrollingDeltaY)
            ? event.scrollingDeltaX
            : event.scrollingDeltaY
        guard abs(delta) > 0.1 else { return }
        let direction = delta > 0 ? -1 : 1
        let count = windows.count
        let newIndex = ((selectedIndex + direction) % count + count) % count
        onSelect?(newIndex)
        selectFromKeyboard(index: newIndex)
    }
}

private final class BarView: NSView {
    override var isFlipped: Bool { true }
}

/// A transparent click target covering the screen outside the bar.
private final class ClickView: NSView {
    var onClick: (() -> Void)?

    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
