import AppKit

/// Brings one of NeoHyperSwitch's own windows (Preferences, Setup) to the
/// front of the *current* Space.
///
/// An `LSUIElement` app has no Dock icon and is usually inactive, which makes
/// a plain `makeKeyAndOrderFront` unreliable:
///  - without `.moveToActiveSpace` the window stays on whichever Space it was
///    last shown on, so it appears "nowhere" and you need Mission Control;
///  - macOS 14+ cooperative activation can refuse `NSApp.activate()` when no
///    other app yields, leaving the window behind the frontmost app.
/// `orderFrontRegardless()` puts the window on top even if activation was
/// refused, and the explicit activation request makes it key when allowed.
@MainActor
enum WindowPresenter {
    static func bringToFront(_ window: NSWindow?, center: Bool = false) {
        guard let window else { return }
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.collectionBehavior.remove(.canJoinAllSpaces)
        if center || !window.isVisible {
            window.center()
        }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.unhide(nil)
        activateApp()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()

        // Activation is asynchronous; if it was still pending, make the window
        // key once more on the next run-loop turn.
        DispatchQueue.main.async {
            guard window.isVisible else { return }
            if !NSApp.isActive {
                activateApp()
            }
            window.makeKeyAndOrderFront(nil)
        }
    }

    private static func activateApp() {
        // `activate(ignoringOtherApps:)` is deprecated but remains the most
        // reliable way for a background accessory app to take focus when the
        // user explicitly asked for one of its windows.
        NSApp.activate(ignoringOtherApps: true)
    }
}
