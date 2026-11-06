import AppKit

/// An original switcher strip, deliberately distinct from Screen Mirroring.
@MainActor
enum StatusBarIcon {
    static func image(warning: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            draw(warning: warning)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "NeoHyperSwitch"
        return image
    }

    static func draw(warning: Bool) {
        NSColor.black.setStroke()
        NSColor.black.setFill()
        // Half-point boundaries keep these 1 pt outlines sharp on both menu-bar scales.
        for x: CGFloat in [0.5, 13.5] {
            let card = NSBezierPath(roundedRect: NSRect(x: x, y: 5.5, width: 4, height: 7), xRadius: 1, yRadius: 1)
            card.lineWidth = 1
            card.stroke()
        }
        let selected = NSBezierPath(roundedRect: NSRect(x: 6, y: 3, width: 6, height: 12), xRadius: 1.5, yRadius: 1.5)
        selected.fill()
        // A tiny transparent title-bar inset makes the filled card read as a window.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
        NSBezierPath(roundedRect: NSRect(x: 7, y: 12, width: 4, height: 1), xRadius: 0.5, yRadius: 0.5).fill()
        NSGraphicsContext.restoreGraphicsState()

        if warning {
            let badge = NSBezierPath(ovalIn: NSRect(x: 10, y: 0, width: 8, height: 8))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            NSBezierPath(ovalIn: NSRect(x: 9, y: -1, width: 10, height: 10)).fill()
            NSGraphicsContext.restoreGraphicsState()
            NSColor.black.setFill()
            badge.fill()
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            NSBezierPath(roundedRect: NSRect(x: 13.5, y: 3.5, width: 1, height: 3), xRadius: 0.5, yRadius: 0.5).fill()
            NSBezierPath(ovalIn: NSRect(x: 13.5, y: 1.5, width: 1, height: 1)).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
