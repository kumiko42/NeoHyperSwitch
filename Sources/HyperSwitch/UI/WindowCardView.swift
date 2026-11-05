import AppKit

@MainActor
final class WindowCardView: NSView {
    var onActivate: ((Int) -> Void)?

    private(set) var index: Int = -1
    private(set) var windowID: CGWindowID = 0

    private let thumbnailBackground = NSView()
    private let thumbnailView = NSImageView()
    private let placeholderIcon = NSImageView()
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

        titleLabel.font = .systemFont(ofSize: 14, weight: .regular)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.92)
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        addSubview(thumbnailBackground)
        thumbnailBackground.addSubview(thumbnailView)
        thumbnailBackground.addSubview(placeholderIcon)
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
        titleLabel.stringValue = window.displayTitle
        setThumbnail(image, appIcon: appIconImage)
        setSelected(selected)
    }

    func setThumbnail(_ image: NSImage?, appIcon: NSImage? = nil) {
        if let image {
            thumbnailView.image = image
            thumbnailView.isHidden = false
            placeholderIcon.isHidden = true
        } else {
            thumbnailView.image = nil
            thumbnailView.isHidden = true
            placeholderIcon.isHidden = false
            if let appIcon {
                placeholderIcon.image = appIcon
            }
        }
    }

    func setSelected(_ selected: Bool) {
        layer?.backgroundColor = selected
            ? NSColor(calibratedWhite: 1, alpha: 0.19).cgColor
            : NSColor.clear.cgColor
        thumbnailBackground.layer?.borderWidth = selected ? 1 : 0
        thumbnailBackground.layer?.borderColor = NSColor.white.withAlphaComponent(0.58).cgColor
        titleLabel.font = .systemFont(
            ofSize: 14,
            weight: selected ? .semibold : .regular
        )
        titleLabel.textColor = selected
            ? .white
            : NSColor.white.withAlphaComponent(0.92)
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
            dx: max(0, thumbnailBackground.bounds.width * 0.34),
            dy: max(0, thumbnailBackground.bounds.height * 0.32)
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
