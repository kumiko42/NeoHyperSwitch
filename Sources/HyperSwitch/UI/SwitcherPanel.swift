import AppKit

@MainActor
final class SwitcherPanel: NSPanel {
    var onCancel: (() -> Void)?
    private var hideGeneration = UUID()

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
        sharingType = .none
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(on screen: NSScreen) {
        hideGeneration = UUID()
        setFrame(screen.frame, display: true)
        // Do not use NSAnimationContext here: an accessory app is normally
        // inactive when the panel appears, and AppKit can leave a background
        // window animator at alpha 0, making the whole switcher invisible.
        alphaValue = 1
        orderFrontRegardless()
    }

    func hide(animated: Bool = false) {
        guard animated, isVisible else {
            orderOut(nil)
            alphaValue = 1
            return
        }

        let generation = UUID()
        hideGeneration = generation

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, self.hideGeneration == generation else { return }
            self.orderOut(nil)
            self.alphaValue = 1
        }

        // Background accessory apps do not always run AppKit animations;
        // guarantee that the panel leaves the screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.hideGeneration == generation, self.isVisible else { return }
            self.orderOut(nil)
            self.alphaValue = 1
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
