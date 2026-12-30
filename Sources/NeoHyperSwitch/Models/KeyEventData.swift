import CoreGraphics

/// A key press, copied out of the event tap so it can cross threads.
struct KeyEventData: Sendable {
    let keyCode: Int64
    let modifiers: CGEventFlags

    var hasShift: Bool { modifiers.contains(.maskShift) }
}
