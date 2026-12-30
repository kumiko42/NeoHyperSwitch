import AppKit

/// Picks the screen the switcher opens on.
@MainActor
enum ScreenLocator {
    static func switcherScreen() -> NSScreen? {
        switch AppSettings.shared.screenChoice {
        case .active:
            let mouse = NSEvent.mouseLocation
            return NSScreen.screens.first { $0.frame.contains(mouse) } ?? mainScreen
        case .main:
            return mainScreen
        }
    }

    /// CGWindowList bounds use Quartz coordinates (origin at the top-left of
    /// the primary display), while NSScreen.frame uses Cocoa coordinates
    /// (origin at the bottom-left). Convert before comparing.
    static func quartzFrame(for screen: NSScreen) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        return CGRect(
            x: screen.frame.minX,
            y: primaryHeight - screen.frame.maxY,
            width: screen.frame.width,
            height: screen.frame.height
        )
    }

    private static var mainScreen: NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }
}
