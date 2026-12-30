import CoreGraphics
import Foundation

/// One entry of the WindowServer's window list.
struct ServerWindow {
    let id: CGWindowID
    let pid: pid_t
    let layer: Int
    let alpha: Double
    let bounds: CGRect
    let isOnScreen: Bool
    let title: String
    let ownerName: String?
    let sharingState: Int

    /// Returns nil when a mandatory field is missing or malformed.
    fileprivate init?(_ raw: [String: Any]) {
        guard
            let id = (raw[kCGWindowNumber as String] as? NSNumber)?.uint32Value, id > 0,
            let pid = (raw[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
            let layer = (raw[kCGWindowLayer as String] as? NSNumber)?.intValue,
            let alpha = (raw[kCGWindowAlpha as String] as? NSNumber)?.doubleValue,
            let boundsDictionary = raw[kCGWindowBounds as String] as? [String: Any],
            let bounds = CGRect(dictionaryRepresentation: boundsDictionary as CFDictionary)
        else { return nil }
        self.id = id
        self.pid = pid
        self.layer = layer
        self.alpha = alpha
        self.bounds = bounds
        isOnScreen = (raw[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
        title = raw[kCGWindowName as String] as? String ?? ""
        ownerName = raw[kCGWindowOwnerName as String] as? String
        sharingState = (raw[kCGWindowSharingState as String] as? NSNumber)?.intValue ?? 1
    }
}

/// Typed access to `CGWindowListCopyWindowInfo`. Never talks to other
/// applications, so it cannot be blocked by one that hangs.
enum WindowServer {
    /// All windows, front to back. Asking for on-screen windows only is
    /// significantly cheaper than walking the full list (~400 windows).
    static func windows(onScreenOnly: Bool) -> [ServerWindow] {
        let options: CGWindowListOption = onScreenOnly
            ? [.optionOnScreenOnly, .excludeDesktopElements]
            : [.optionAll, .excludeDesktopElements]
        return copy(options, relativeTo: kCGNullWindowID)
    }

    static func window(_ id: CGWindowID) -> ServerWindow? {
        copy(.optionIncludingWindow, relativeTo: id).first { $0.id == id }
    }

    private static func copy(_ options: CGWindowListOption, relativeTo id: CGWindowID) -> [ServerWindow] {
        guard let raw = CGWindowListCopyWindowInfo(options, id) as? [[String: Any]] else {
            Log.error("CGWindowListCopyWindowInfo returned no windows")
            return []
        }
        return raw.compactMap(ServerWindow.init)
    }
}
