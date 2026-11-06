import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

enum Permissions {
    enum Pane {
        case accessibility
        case screenRecording
        case inputMonitoring

        var settingsURL: URL? {
            let path: String
            switch self {
            case .accessibility:
                path = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            case .screenRecording:
                path = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
            case .inputMonitoring:
                path = "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
            }
            return URL(string: path)
        }
    }

    static var accessibility: Bool {
        AXIsProcessTrusted()
    }

    static var screenRecording: Bool {
        CGPreflightScreenCaptureAccess()
    }

    static var inputMonitoring: Bool {
        CGPreflightListenEventAccess()
    }

    static var eventTapLikelyWorks: Bool {
        accessibility
    }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    @MainActor
    static func requestScreenRecording() -> Bool {
        // On macOS 26/27 an LSUIElement app sometimes fails to appear in the
        // Screen Recording list unless it is active before requesting access.
        NSApp.activate()
        return CGRequestScreenCaptureAccess()
    }

    @discardableResult
    @MainActor
    static func requestInputMonitoring() -> Bool {
        NSApp.activate()
        return CGRequestListenEventAccess()
    }

    static func open(_ pane: Pane) {
        guard let url = pane.settingsURL else { return }
        NSWorkspace.shared.open(url)
    }

    static func snapshotDescription() -> String {
        "accessibility=\(accessibility) screenRecording=\(screenRecording) inputMonitoring=\(inputMonitoring)"
    }
}
