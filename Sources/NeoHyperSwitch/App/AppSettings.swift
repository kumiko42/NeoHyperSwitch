import AppKit
import Foundation

enum ThumbnailQuality: Int, CaseIterable, Sendable {
    case low = 0
    case medium = 1
    case high = 2

    @MainActor var title: String {
        switch self {
        case .low: return tr("Low (faster)")
        case .medium: return tr("Medium")
        case .high: return tr("High (sharpest)")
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

    @MainActor var title: String {
        switch self {
        case .active: return tr("Active Screen")
        case .main: return tr("Main Screen")
        }
    }
}

enum AppearanceTheme: Int, CaseIterable {
    case system = 0
    case dark = 1
    case light = 2

    @MainActor var title: String {
        switch self {
        case .system: return tr("System Default")
        case .dark: return tr("Dark")
        case .light: return tr("Light")
        }
    }
}

/// The small app icon drawn in the middle of each window preview.
enum AppIconBadge: Int, CaseIterable {
    case hidden = 0
    case small = 1
    case medium = 2
    case large = 3

    @MainActor var title: String {
        switch self {
        case .hidden: return tr("None")
        case .small: return tr("Small")
        case .medium: return tr("Medium")
        case .large: return tr("Large")
        }
    }

    /// Icon edge length for a preview of the given width, in points.
    func size(forPreviewWidth width: CGFloat) -> CGFloat? {
        switch self {
        case .hidden: return nil
        case .small: return min(24, max(16, width * 0.13))
        case .medium: return min(34, max(20, width * 0.19))
        case .large: return min(56, max(30, width * 0.30))
        }
    }
}

enum HideAnimation: Int, CaseIterable {
    case none = 0
    case fade = 1

    @MainActor var title: String {
        switch self {
        case .none: return tr("None")
        case .fade: return tr("Fade")
        }
    }
}

@MainActor
final class AppSettings {
    static let shared = AppSettings()
    static let changedNotification = Notification.Name("NeoHyperSwitchSettingsChanged")

    /// Bundle identifier used before the NeoHyperSwitch rename. Its
    /// preferences are imported once on first launch.
    static let legacyBundleID = "com.hyperswitch.ng"

    private enum Key {
        static let language = "language"
        static let includeMinimized = "includeMinimizedWindows"
        static let hideOverlays = "hideOverlayWindows"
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
        static let showDelayMS = "switcherShowDelayMS"
        static let includeAllWindows = "includeAllWindows"
        static let migratedLegacyDefaults = "migratedLegacyDefaults"
        static let screenChoice = "screenChoice"
        static let shiftCyclesBackwards = "shiftCyclesBackwards"
        static let showInDock = "showInDock"
        static let showInMenuBar = "showInMenuBar"
        static let showLargeAppIcons = "showLargeAppIcons"
        static let appearanceTheme = "appearanceTheme"
        static let hideAnimation = "hideAnimation"
        static let appIconBadge = "appIconBadge"
        static let appSwitcherWindowPreviews = "appSwitcherWindowPreviews"
        static let windowSortMode = "windowSortMode"
        static let appOrder = "appOrderBundleIDs"
    }

    private let defaults = UserDefaults.standard

    private init() {}

    func registerDefaults() {
        // `includeMinimized` is left out, see `splitOffscreenSettingIfNeeded`.
        defaults.register(defaults: [
            Key.language: AppLanguage.system.rawValue,
            Key.hideOverlays: false,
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
            Key.showDelayMS: 120,
            Key.includeAllWindows: true,
            Key.screenChoice: ScreenChoice.active.rawValue,
            Key.shiftCyclesBackwards: true,
            Key.showInDock: false,
            Key.showInMenuBar: true,
            Key.showLargeAppIcons: false,
            Key.appearanceTheme: AppearanceTheme.system.rawValue,
            Key.hideAnimation: HideAnimation.none.rawValue,
            Key.appIconBadge: AppIconBadge.medium.rawValue,
            Key.appSwitcherWindowPreviews: true,
            Key.windowSortMode: WindowSortMode.recentWindows.rawValue
        ])
    }

    var language: AppLanguage {
        get { defaults.string(forKey: Key.language).flatMap(AppLanguage.init) ?? .system }
        set {
            // Also for the parts macOS provides, such as the file dialog; those
            // follow at the next launch.
            if newValue == .system {
                defaults.removeObject(forKey: AppLanguage.systemKey)
            } else {
                defaults.set([newValue.rawValue], forKey: AppLanguage.systemKey)
            }
            set(Key.language, newValue.rawValue)
        }
    }

    var includeMinimizedWindows: Bool {
        get { defaults.bool(forKey: Key.includeMinimized) }
        set { set(Key.includeMinimized, newValue) }
    }

    /// Click-through overlays, which some tools spread over the whole screen.
    var hideOverlayWindows: Bool {
        get { defaults.bool(forKey: Key.hideOverlays) }
        set { set(Key.hideOverlays, newValue) }
    }

    /// Windows on other Spaces and of hidden applications.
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

    /// How long ⌘Tab must be held before the switcher panel appears. A
    /// quicker ⌘Tab tap switches straight to the previous window without the
    /// panel ever being drawn, which removes the "flash" on fast switches.
    var showDelayMS: Int {
        get { defaults.integer(forKey: Key.showDelayMS) }
        set { set(Key.showDelayMS, min(1000, max(0, newValue))) }
    }

    /// Mission Control parity: also list windows of background-only agents,
    /// floating/modal dialogs that have a title, and NeoHyperSwitch's own
    /// windows (Preferences, Setup).
    var includeAllWindows: Bool {
        get { defaults.bool(forKey: Key.includeAllWindows) }
        set { set(Key.includeAllWindows, newValue) }
    }

    /// Whether windows are listed individually or together with the other
    /// windows of their application.
    var windowSortMode: WindowSortMode {
        get { WindowSortMode(rawValue: defaults.integer(forKey: Key.windowSortMode)) ?? .recentWindows }
        set { set(Key.windowSortMode, newValue.rawValue) }
    }

    /// Bundle IDs, most recently active first. State rather than a
    /// preference, so changing it does not post `changedNotification`.
    var appOrderBundleIDs: [String] {
        defaults.stringArray(forKey: Key.appOrder) ?? []
    }

    func noteActivatedApp(_ bundleID: String) {
        var order = RecencyList(limit: 64, elements: appOrderBundleIDs)
        guard order.first != bundleID else { return }
        order.promote(bundleID)
        defaults.set(order.elements, forKey: Key.appOrder)
    }

    func clearAppOrder() {
        defaults.removeObject(forKey: Key.appOrder)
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

    var appIconBadge: AppIconBadge {
        get { AppIconBadge(rawValue: defaults.integer(forKey: Key.appIconBadge)) ?? .medium }
        set { set(Key.appIconBadge, newValue.rawValue) }
    }

    var appSwitcherWindowPreviews: Bool {
        get { defaults.bool(forKey: Key.appSwitcherWindowPreviews) }
        set { set(Key.appSwitcherWindowPreviews, newValue) }
    }

    func resetToDefaults() {
        if language != .system { language = .system }
        includeMinimizedWindows = false
        for key in [
            Key.hideOverlays,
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
            Key.showDelayMS,
            Key.includeAllWindows,
            Key.screenChoice,
            Key.shiftCyclesBackwards,
            Key.showInDock,
            Key.showInMenuBar,
            Key.showLargeAppIcons,
            Key.appearanceTheme,
            Key.hideAnimation,
            Key.appIconBadge,
            Key.appSwitcherWindowPreviews,
            Key.windowSortMode,
            Key.appOrder
        ] {
            defaults.removeObject(forKey: key)
        }
        registerDefaults()
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }

    /// Copies preferences written by the app before it was renamed (bundle ID
    /// `com.hyperswitch.ng`). Runs once; the legacy domain is left untouched.
    func migrateLegacyDefaultsIfNeeded() {
        guard !defaults.bool(forKey: Key.migratedLegacyDefaults) else { return }
        defaults.set(true, forKey: Key.migratedLegacyDefaults)
        guard let legacy = defaults.persistentDomain(forName: Self.legacyBundleID) else { return }

        let carried: Set<String> = [
            Key.includeOffscreen, Key.includeOtherScreens, Key.thumbnailQuality,
            Key.thumbnailSize, Key.excludedBundleIDs, Key.completedOnboarding,
            Key.allWindowsModifiers, Key.allWindowsEnabled, Key.currentAppEnabled,
            Key.currentAppModifiers, Key.currentAppKeyCode, Key.screenChoice,
            Key.shiftCyclesBackwards, Key.showInDock, Key.showInMenuBar,
            Key.showLargeAppIcons, Key.appearanceTheme, Key.hideAnimation,
            Key.appIconBadge, Key.appOrder
        ]
        var count = 0
        for (key, value) in legacy where carried.contains(key) {
            defaults.set(value, forKey: key)
            count += 1
        }
        Log.info("Imported \(count) preferences from \(Self.legacyBundleID)")
    }

    /// Up to 2.0.0 one setting covered minimized windows and other Spaces.
    /// Runs until the new setting has a value of its own.
    func splitOffscreenSettingIfNeeded() {
        guard defaults.object(forKey: Key.includeMinimized) == nil else { return }
        defaults.set(includeOffscreenWindows, forKey: Key.includeMinimized)
    }

    private func set(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }
}
