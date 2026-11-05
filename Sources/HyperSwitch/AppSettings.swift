import AppKit
import Foundation

enum ThumbnailQuality: Int, CaseIterable, Sendable {
    case low = 0
    case medium = 1
    case high = 2

    var title: String {
        switch self {
        case .low: return "Low (faster)"
        case .medium: return "Medium"
        case .high: return "High (sharpest)"
        }
    }

    /// Maximum width of the captured image in pixels. The strip displays
    /// previews at roughly 164 x 120 points; 480 px is already sharp on a 2x
    /// display and keeps first-frame capture fast.
    var maxPixelWidth: Int {
        switch self {
        case .low: return 320
        case .medium: return 480
        case .high: return 720
        }
    }
}

enum ScreenChoice: Int, CaseIterable {
    case active = 0
    case main = 1

    var title: String {
        switch self {
        case .active: return "Active Screen"
        case .main: return "Main Screen"
        }
    }
}

enum AppearanceTheme: Int, CaseIterable {
    case system = 0
    case dark = 1
    case light = 2

    var title: String {
        switch self {
        case .system: return "System Default"
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }
}

enum HideAnimation: Int, CaseIterable {
    case none = 0
    case fade = 1

    var title: String {
        switch self {
        case .none: return "None"
        case .fade: return "Fade"
        }
    }
}

@MainActor
final class AppSettings {
    static let shared = AppSettings()
    static let changedNotification = Notification.Name("HyperSwitchSettingsChanged")

    private enum Key {
        static let includeOffscreen = "includeOffscreenWindows"
        static let includeOtherScreens = "includeOtherScreens"
        static let thumbnailQuality = "thumbnailQuality"
        static let thumbnailSize = "thumbnailSize"
        static let excludedBundleIDs = "excludedBundleIDs"
        static let completedOnboarding = "completedOnboarding"
        static let allWindowsModifiers = "allWindowsModifiers"
        static let allWindowsEnabled = "allWindowsEnabled"
        static let currentAppEnabled = "currentAppEnabled"
        static let currentAppModifiers = "currentAppModifiers"
        static let currentAppKeyCode = "currentAppKeyCode"
        static let activationDelayMS = "activationDelayMS"
        static let screenChoice = "screenChoice"
        static let shiftCyclesBackwards = "shiftCyclesBackwards"
        static let showInDock = "showInDock"
        static let showInMenuBar = "showInMenuBar"
        static let showLargeAppIcons = "showLargeAppIcons"
        static let appearanceTheme = "appearanceTheme"
        static let hideAnimation = "hideAnimation"
        static let appSwitcherWindowPreviews = "appSwitcherWindowPreviews"
    }

    private let defaults = UserDefaults.standard

    private init() {}

    func registerDefaults() {
        defaults.register(defaults: [
            Key.includeOffscreen: false,
            Key.includeOtherScreens: false,
            Key.thumbnailQuality: ThumbnailQuality.medium.rawValue,
            Key.thumbnailSize: 176.0,
            Key.excludedBundleIDs: "",
            Key.completedOnboarding: false,
            Key.allWindowsModifiers: NSEvent.ModifierFlags.command.rawValue,
            Key.allWindowsEnabled: true,
            Key.currentAppEnabled: true,
            Key.currentAppModifiers: NSEvent.ModifierFlags.command.rawValue,
            Key.currentAppKeyCode: 50,
            Key.activationDelayMS: 60,
            Key.screenChoice: ScreenChoice.active.rawValue,
            Key.shiftCyclesBackwards: true,
            Key.showInDock: false,
            Key.showInMenuBar: true,
            Key.showLargeAppIcons: false,
            Key.appearanceTheme: AppearanceTheme.system.rawValue,
            Key.hideAnimation: HideAnimation.none.rawValue,
            Key.appSwitcherWindowPreviews: true
        ])
    }

    var includeOffscreenWindows: Bool {
        get { defaults.bool(forKey: Key.includeOffscreen) }
        set { set(Key.includeOffscreen, newValue) }
    }

    var includeOtherScreens: Bool {
        get { defaults.bool(forKey: Key.includeOtherScreens) }
        set { set(Key.includeOtherScreens, newValue) }
    }

    var thumbnailQuality: ThumbnailQuality {
        get {
            ThumbnailQuality(rawValue: defaults.integer(forKey: Key.thumbnailQuality)) ?? .medium
        }
        set { set(Key.thumbnailQuality, newValue.rawValue) }
    }

    var thumbnailSize: Double {
        get {
            let value = defaults.double(forKey: Key.thumbnailSize)
            return value > 0 ? value : 176
        }
        set { set(Key.thumbnailSize, min(240, max(120, newValue))) }
    }

    var excludedBundleIDs: Set<String> {
        get {
            let raw = defaults.string(forKey: Key.excludedBundleIDs) ?? ""
            return Set(
                raw
                    .split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == ";" || $0 == " " })
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
        }
        set {
            defaults.set(newValue.sorted().joined(separator: "\n"), forKey: Key.excludedBundleIDs)
        }
    }

    var excludedBundleIDsText: String {
        get { defaults.string(forKey: Key.excludedBundleIDs) ?? "" }
        set {
            let normalized = newValue
                .split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == ";" || $0 == " " })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            defaults.set(normalized, forKey: Key.excludedBundleIDs)
        }
    }

    var completedOnboarding: Bool {
        get { defaults.bool(forKey: Key.completedOnboarding) }
        set { set(Key.completedOnboarding, newValue) }
    }

    var allWindowsModifiers: UInt {
        get {
            let value = defaults.integer(forKey: Key.allWindowsModifiers)
            return value != 0 ? UInt(value) : NSEvent.ModifierFlags.command.rawValue
        }
        set { set(Key.allWindowsModifiers, Int(newValue)) }
    }

    var allWindowsEnabled: Bool {
        get { defaults.bool(forKey: Key.allWindowsEnabled) }
        set { set(Key.allWindowsEnabled, newValue) }
    }

    var currentAppEnabled: Bool {
        get { defaults.bool(forKey: Key.currentAppEnabled) }
        set { set(Key.currentAppEnabled, newValue) }
    }

    var currentAppModifiers: UInt {
        get {
            let value = defaults.integer(forKey: Key.currentAppModifiers)
            return value != 0 ? UInt(value) : NSEvent.ModifierFlags.command.rawValue
        }
        set { set(Key.currentAppModifiers, Int(newValue)) }
    }

    var currentAppKeyCode: Int64 {
        get {
            let value = defaults.integer(forKey: Key.currentAppKeyCode)
            return value != 0 ? Int64(value) : 50
        }
        set { set(Key.currentAppKeyCode, Int(newValue)) }
    }

    var activationDelayMS: Int {
        get { defaults.integer(forKey: Key.activationDelayMS) }
        set { set(Key.activationDelayMS, min(1000, max(0, newValue))) }
    }

    var screenChoice: ScreenChoice {
        get { ScreenChoice(rawValue: defaults.integer(forKey: Key.screenChoice)) ?? .active }
        set { set(Key.screenChoice, newValue.rawValue) }
    }

    var shiftCyclesBackwards: Bool {
        get { defaults.bool(forKey: Key.shiftCyclesBackwards) }
        set { set(Key.shiftCyclesBackwards, newValue) }
    }

    var showInDock: Bool {
        get { defaults.bool(forKey: Key.showInDock) }
        set { set(Key.showInDock, newValue) }
    }

    var showInMenuBar: Bool {
        get { defaults.bool(forKey: Key.showInMenuBar) }
        set { set(Key.showInMenuBar, newValue) }
    }

    var showLargeAppIcons: Bool {
        get { defaults.bool(forKey: Key.showLargeAppIcons) }
        set { set(Key.showLargeAppIcons, newValue) }
    }

    var appearanceTheme: AppearanceTheme {
        get { AppearanceTheme(rawValue: defaults.integer(forKey: Key.appearanceTheme)) ?? .system }
        set { set(Key.appearanceTheme, newValue.rawValue) }
    }

    var hideAnimation: HideAnimation {
        get { HideAnimation(rawValue: defaults.integer(forKey: Key.hideAnimation)) ?? .none }
        set { set(Key.hideAnimation, newValue.rawValue) }
    }

    var appSwitcherWindowPreviews: Bool {
        get { defaults.bool(forKey: Key.appSwitcherWindowPreviews) }
        set { set(Key.appSwitcherWindowPreviews, newValue) }
    }

    func resetToDefaults() {
        for key in [
            Key.includeOffscreen,
            Key.includeOtherScreens,
            Key.thumbnailQuality,
            Key.thumbnailSize,
            Key.excludedBundleIDs,
            Key.completedOnboarding,
            Key.allWindowsModifiers,
            Key.allWindowsEnabled,
            Key.currentAppEnabled,
            Key.currentAppModifiers,
            Key.currentAppKeyCode,
            Key.activationDelayMS,
            Key.screenChoice,
            Key.shiftCyclesBackwards,
            Key.showInDock,
            Key.showInMenuBar,
            Key.showLargeAppIcons,
            Key.appearanceTheme,
            Key.hideAnimation,
            Key.appSwitcherWindowPreviews
        ] {
            defaults.removeObject(forKey: key)
        }
        defaults.removeObject(forKey: "appOrderBundleIDs")
        registerDefaults()
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }

    private func set(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }
}
