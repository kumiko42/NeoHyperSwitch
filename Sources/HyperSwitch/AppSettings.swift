import Foundation

enum ThumbnailQuality: Int, CaseIterable, Sendable {
    case low = 0
    case medium = 1
    case high = 2

    var title: String {
        switch self {
        case .low: return "Low (fastest)"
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

@MainActor
final class AppSettings {
    static let shared = AppSettings()

    private enum Key {
        static let includeOffscreen = "includeOffscreenWindows"
        static let thumbnailQuality = "thumbnailQuality"
        static let excludedBundleIDs = "excludedBundleIDs"
        static let completedOnboarding = "completedOnboarding"
    }

    private let defaults = UserDefaults.standard

    private init() {}

    func registerDefaults() {
        defaults.register(defaults: [
            Key.includeOffscreen: false,
            Key.thumbnailQuality: ThumbnailQuality.medium.rawValue,
            Key.excludedBundleIDs: "",
            Key.completedOnboarding: false
        ])
    }

    var includeOffscreenWindows: Bool {
        get { defaults.bool(forKey: Key.includeOffscreen) }
        set { defaults.set(newValue, forKey: Key.includeOffscreen) }
    }

    var thumbnailQuality: ThumbnailQuality {
        get {
            ThumbnailQuality(rawValue: defaults.integer(forKey: Key.thumbnailQuality)) ?? .medium
        }
        set { defaults.set(newValue.rawValue, forKey: Key.thumbnailQuality) }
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
        set { defaults.set(newValue, forKey: Key.completedOnboarding) }
    }
}
