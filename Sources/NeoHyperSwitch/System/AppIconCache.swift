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
            icon = Self.icon(ofBundleAt: bundleURL)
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

    /// Helper processes that show windows, like "Steam Helper", often have no
    /// icon. The application they are part of does.
    private static func icon(ofBundleAt url: URL) -> NSImage {
        guard iconName(ofBundleAt: url) == nil else { return NSWorkspace.shared.icon(forFile: url.path) }
        var parent = url.deletingLastPathComponent()
        while parent.path != "/" {
            if let name = iconName(ofBundleAt: parent) {
                // Not every enclosing bundle is called .app (Steam's is not),
                // and the system shows a folder for those.
                return parent.pathExtension == "app"
                    ? NSWorkspace.shared.icon(forFile: parent.path)
                    : Bundle(url: parent)?.image(forResource: name) ?? NSWorkspace.shared.icon(forFile: url.path)
            }
            parent.deleteLastPathComponent()
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private static func iconName(ofBundleAt url: URL) -> String? {
        let info = CFBundleCopyInfoDictionaryInDirectory(url as CFURL) as? [String: Any]
        return ["CFBundleIconFile", "CFBundleIconName"]
            .compactMap { info?[$0] as? String }
            .first { !$0.isEmpty }
    }
}
