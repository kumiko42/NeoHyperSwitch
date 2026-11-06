import AppKit

/// Tracks application activation order across launches. Window-level ordering
/// inside an app comes from CGWindowList's front-to-back order; app-level
/// ordering needs this small MRU list because macOS has no public API for it.
@MainActor
final class AppOrderTracker {
    private static let defaultsKey = "appOrderBundleIDs"
    private let defaults = UserDefaults.standard

    private var orderedBundleIDs: [String] = []
    private var orderedPIDs: [pid_t] = []
    private var observer: NSObjectProtocol?

    init() {
        orderedBundleIDs = defaults.stringArray(forKey: Self.defaultsKey) ?? []
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return }
            Task { @MainActor [weak self] in
                self?.noteActivated(pid: application.processIdentifier)
            }
        }
    }

    deinit {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    func noteActivated(pid: pid_t) {
        guard pid > 0 else { return }

        if let index = orderedPIDs.firstIndex(of: pid) {
            orderedPIDs.remove(at: index)
        }
        orderedPIDs.insert(pid, at: 0)
        if orderedPIDs.count > 64 {
            orderedPIDs.removeLast(orderedPIDs.count - 64)
        }

        if let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier {
            if let index = orderedBundleIDs.firstIndex(of: bundleID) {
                orderedBundleIDs.remove(at: index)
            }
            orderedBundleIDs.insert(bundleID, at: 0)
            if orderedBundleIDs.count > 64 {
                orderedBundleIDs.removeLast(orderedBundleIDs.count - 64)
            }
            defaults.set(orderedBundleIDs, forKey: Self.defaultsKey)
        }
    }

    func orderedPIDs(frontmost: pid_t?, running: [pid_t]) -> [pid_t] {
        let runningSet = Set(running)
        var result: [pid_t] = []

        if let frontmost, runningSet.contains(frontmost) {
            result.append(frontmost)
        }

        // Observed PID history is more accurate than bundle-ID history when
        // multiple instances of the same app are running.
        for pid in orderedPIDs where runningSet.contains(pid) && !result.contains(pid) {
            result.append(pid)
        }

        // Persisted bundle-ID MRU is the closest match to the original
        // NeoHyperSwitch's application order across launches.
        for bundleID in orderedBundleIDs {
            guard
                let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
                runningSet.contains(app.processIdentifier),
                !result.contains(app.processIdentifier)
            else { continue }
            result.append(app.processIdentifier)
        }

        for pid in running where !result.contains(pid) {
            result.append(pid)
        }
        return result
    }

    func reset() {
        orderedPIDs.removeAll()
        orderedBundleIDs.removeAll()
        defaults.removeObject(forKey: Self.defaultsKey)
    }
}
