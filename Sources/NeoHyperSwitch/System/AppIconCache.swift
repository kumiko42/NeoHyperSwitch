import AppKit

@MainActor
final class AppIconCache {
    private var icons: [String: NSImage] = [:]

    func icon(for bundleID: String?, pid: pid_t) -> NSImage {
        let key = bundleID ?? "pid:\(pid)"
        if let cached = icons[key] {
            return cached
        }

        let application = NSRunningApplication(processIdentifier: pid)
        let icon: NSImage
        if let bundleURL = application?.bundleURL {
            icon = NSWorkspace.shared.icon(forFile: bundleURL.path)
        } else if let applicationIcon = application?.icon {
            icon = applicationIcon
        } else {
            icon = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: "Application") ?? NSImage()
        }

        // NSWorkspace returns a multi-representation image; constraining the
        // logical size keeps card layout stable without throwing away Retina
        // representations.
        icon.size = NSSize(width: 64, height: 64)
        icons[key] = icon
        return icon
    }

    func clear() {
        icons.removeAll()
    }
}
