import AppKit

@MainActor
private func runApplication() {
    let application = NSApplication.shared
    // Import pre-rename preferences before AppDelegate builds services such
    // as FocusTracker, which read UserDefaults.
    AppSettings.shared.registerDefaults()
    AppSettings.shared.migrateLegacyDefaultsIfNeeded()
    AppSettings.shared.splitOffscreenSettingIfNeeded()
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    application.run()
}

// Top-level code is not main-actor isolated in Swift 5 language mode, but it
// always runs on the main thread for an AppKit executable.
MainActor.assumeIsolated {
    runApplication()
}
