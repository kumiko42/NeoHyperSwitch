import AppKit

/// Where a preview goes inside its slot on a card.
enum PreviewLayout {
    /// The largest rectangle with the proportions of `size` that fits in
    /// `slot`, centred and on whole points. The preview takes the shape of its
    /// window, so there is never an empty band next to it.
    static func fit(_ size: CGSize, in slot: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0, slot.width > 0, slot.height > 0 else { return slot }
        let scale = min(slot.width / size.width, slot.height / size.height)
        let width = max(1, (size.width * scale).rounded())
        let height = max(1, (size.height * scale).rounded())
        return CGRect(
            x: slot.minX + ((slot.width - width) / 2).rounded(),
            y: slot.minY + ((slot.height - height) / 2).rounded(),
            width: width,
            height: height
        )
    }
}

@MainActor
final class WindowCardView: NSView {
    var onActivate: ((Int) -> Void)?

    private(set) var index: Int = -1
    private(set) var windowID: CGWindowID = 0
    var largeAppIcons = false
    var appIconBadge: AppIconBadge = .medium {
        didSet {
            guard appIconBadge != oldValue else { return }
            setThumbnail(thumbnailView.image)
            needsLayout = true
        }
    }
    private var isDarkTheme = true
    private var isSelected = false
    private var currentAppIcon: NSImage?
    /// Proportions of the window, used until its preview arrives.
    private var windowSize = CGSize.zero

    private let thumbnailBackground = NSView()
    private let thumbnailView = NSImageView()
    private let placeholderIcon = NSImageView()
    private let appIconOverlay = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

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
        layer?.cornerRadius = 8
        layer?.masksToBounds = false
        layer?.backgroundColor = NSColor.clear.cgColor

        thumbnailBackground.wantsLayer = true
        thumbnailBackground.layer?.cornerRadius = 4
        thumbnailBackground.layer?.masksToBounds = true

        // The view already has the proportions of the image.
        thumbnailView.imageScaling = .scaleAxesIndependently
        thumbnailView.imageAlignment = .alignCenter
        thumbnailView.wantsLayer = true

        placeholderIcon.imageScaling = .scaleProportionallyUpOrDown
        placeholderIcon.alphaValue = 0.9

        appIconOverlay.imageScaling = .scaleProportionallyUpOrDown
        appIconOverlay.alphaValue = 0.96
        appIconOverlay.wantsLayer = true
        appIconOverlay.layer?.shadowColor = NSColor.black.cgColor
        appIconOverlay.layer?.shadowOpacity = 0.5
        appIconOverlay.layer?.shadowRadius = 5
        appIconOverlay.layer?.shadowOffset = CGSize(width: 0, height: -1)
        appIconOverlay.image = nil
        appIconOverlay.isHidden = true

        titleLabel.font = .systemFont(ofSize: 14, weight: .regular)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.92)
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        addSubview(thumbnailBackground)
        thumbnailBackground.addSubview(thumbnailView)
        // Not inside the preview: a narrow window must not clip its icon.
        addSubview(placeholderIcon)
        addSubview(appIconOverlay)
        addSubview(titleLabel)
    }

    func configure(
        index: Int,
        window: WindowInfo,
        image: NSImage?,
        appIconImage: NSImage,
        selected: Bool
    ) {
        self.index = index
        self.windowID = window.id
        currentAppIcon = appIconImage
        windowSize = window.frame.size
        titleLabel.stringValue = window.displayTitle
        titleLabel.toolTip = "\(window.appName)\n\(window.displayTitle)"
        toolTip = titleLabel.toolTip
        setThumbnail(image, appIcon: appIconImage)
        setSelected(selected)
    }

    func setThumbnail(_ image: NSImage?, appIcon: NSImage? = nil) {
        let icon = appIcon ?? currentAppIcon
        if let image {
            thumbnailView.image = image
            thumbnailView.isHidden = false
            placeholderIcon.isHidden = true
            appIconOverlay.image = icon
            appIconOverlay.isHidden = icon == nil || appIconBadge == .hidden
        } else {
            thumbnailView.image = nil
            thumbnailView.isHidden = true
            placeholderIcon.isHidden = false
            appIconOverlay.isHidden = true
            if let icon {
                placeholderIcon.image = icon
            }
        }
        updatePreviewBackground()
        needsLayout = true
    }

    /// Only a missing preview gets a faint backing. A real preview has none:
    /// it would show as dark bands beside the image and in its round corners.
    private func updatePreviewBackground() {
        let placeholder = isDarkTheme
            ? NSColor(calibratedWhite: 1, alpha: 0.08)
            : NSColor(calibratedWhite: 0, alpha: 0.06)
        thumbnailBackground.layer?.backgroundColor =
            (thumbnailView.image == nil ? placeholder : .clear).cgColor
    }

    func setSelected(_ selected: Bool) {
        isSelected = selected
        layer?.backgroundColor = selected
            ? (isDarkTheme
                ? NSColor(calibratedWhite: 1, alpha: 0.19).cgColor
                : NSColor(calibratedWhite: 0, alpha: 0.14).cgColor)
            : NSColor.clear.cgColor
        thumbnailBackground.layer?.borderWidth = selected ? 1 : 0
        thumbnailBackground.layer?.borderColor = isDarkTheme
            ? NSColor.white.withAlphaComponent(0.58).cgColor
            : NSColor.black.withAlphaComponent(0.35).cgColor
        titleLabel.font = .systemFont(
            ofSize: 14,
            weight: selected ? .semibold : .regular
        )
        titleLabel.textColor = isDarkTheme
            ? (selected ? .white : NSColor.white.withAlphaComponent(0.92))
            : (selected ? .black : NSColor.black.withAlphaComponent(0.82))
    }

    func applyTheme(isDark: Bool) {
        isDarkTheme = isDark
        updatePreviewBackground()
        setSelected(isSelected)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let padding: CGFloat = 6
        let labelHeight: CGFloat = 18
        let gap: CGFloat = 4

        let slot = NSRect(
            x: padding,
            y: padding,
            width: max(0, bounds.width - padding * 2),
            height: max(0, bounds.height - padding - labelHeight - gap - 2)
        )
        let preview = PreviewLayout.fit(thumbnailView.image?.size ?? windowSize, in: slot)
        thumbnailBackground.frame = preview
        thumbnailView.frame = thumbnailBackground.bounds

        let placeholderSize = min(slot.width, slot.height) * (largeAppIcons ? 0.6 : 0.36)
        placeholderIcon.frame = centered(placeholderSize, in: preview)
        // Sized by the slot, so all icons match whatever the window's shape.
        appIconOverlay.frame = centered(appIconBadge.size(forPreviewWidth: slot.width) ?? 0, in: preview)

        titleLabel.frame = NSRect(
            x: padding,
            y: bounds.height - labelHeight - 1,
            width: max(0, bounds.width - padding * 2),
            height: labelHeight
        )
    }

    private func centered(_ side: CGFloat, in rect: NSRect) -> NSRect {
        NSRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
    }

    override func mouseDown(with event: NSEvent) {
        guard index >= 0 else { return }
        onActivate?(index)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
