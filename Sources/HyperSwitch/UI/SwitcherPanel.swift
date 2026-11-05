import AppKit

@MainActor
final class SwitcherPanel: NSPanel {
    var onCancel: (() -> Void)?

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        animationBehavior = .none
        isMovable = false
        isMovableByWindowBackground = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(on screen: NSScreen) {
        setFrame(screen.frame, display: true)
        // Do not use NSAnimationContext here: an accessory app is normally
        // inactive when the panel appears, and AppKit can leave a background
        // window animator at alpha 0, making the whole switcher invisible.
        alphaValue = 1
        orderFrontRegardless()
    }

    func hide() {
        orderOut(nil)
        alphaValue = 1
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
