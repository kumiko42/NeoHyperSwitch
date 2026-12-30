import CoreGraphics
import Foundation

/// A single switchable window, built from CGWindowList so that opening the
/// switcher never waits on Accessibility or ScreenCaptureKit.
struct WindowInfo: Identifiable, Sendable {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let bundleID: String?
    let title: String
    let frame: CGRect
    let isOnScreen: Bool
    let isMinimized: Bool
    /// Floating panels, modal dialogs and click-through overlays: stacked
    /// above the window being worked in without being it.
    let isFloating: Bool
    /// Position in the front-to-back window list.
    let zIndex: Int
    let sharingState: Int

    var displayTitle: String {
        title.isEmpty ? appName : title
    }

    var subtitle: String {
        appName
    }

    var cacheKey: CGWindowID { id }
}
