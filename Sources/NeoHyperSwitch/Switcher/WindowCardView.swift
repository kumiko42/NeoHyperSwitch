import AppKit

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
        thumbnailBackground.layer?.cornerRadius = 3
        thumbnailBackground.layer?.masksToBounds = true
        thumbnailBackground.layer?.backgroundColor = NSColor(calibratedWhite: 0.04, alpha: 1).cgColor

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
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
        thumbnailBackground.addSubview(placeholderIcon)
        thumbnailBackground.addSubview(appIconOverlay)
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
        thumbnailBackground.layer?.backgroundColor = isDark
            ? NSColor(calibratedWhite: 0.04, alpha: 1).cgColor
            : NSColor(calibratedWhite: 0.88, alpha: 1).cgColor
        setSelected(isSelected)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let padding: CGFloat = 6
        let labelHeight: CGFloat = 18
        let gap: CGFloat = 4

        thumbnailBackground.frame = NSRect(
            x: padding,
            y: padding,
            width: max(0, bounds.width - padding * 2),
            height: max(0, bounds.height - padding - labelHeight - gap - 2)
        )
        thumbnailView.frame = thumbnailBackground.bounds
        placeholderIcon.frame = thumbnailBackground.bounds.insetBy(
            dx: max(0, thumbnailBackground.bounds.width * (largeAppIcons ? 0.22 : 0.34)),
            dy: max(0, thumbnailBackground.bounds.height * (largeAppIcons ? 0.20 : 0.32))
        )
        let overlaySize = appIconBadge.size(forPreviewWidth: thumbnailBackground.bounds.width) ?? 0
        appIconOverlay.frame = NSRect(
            x: (thumbnailBackground.bounds.width - overlaySize) / 2,
            y: (thumbnailBackground.bounds.height - overlaySize) / 2,
            width: overlaySize,
            height: overlaySize
        )

        titleLabel.frame = NSRect(
            x: padding,
            y: bounds.height - labelHeight - 1,
            width: max(0, bounds.width - padding * 2),
            height: labelHeight
        )
    }

    override func mouseDown(with event: NSEvent) {
        guard index >= 0 else { return }
        onActivate?(index)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
