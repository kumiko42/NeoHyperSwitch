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

    /// Orders the PIDs that currently own switchable windows.
    ///
    /// `bundleIDs` maps those PIDs to their bundle identifiers. It is passed
    /// in (the enumerator already resolved every `NSRunningApplication`) so
    /// this hot path never calls `runningApplications(withBundleIdentifier:)`,
    /// which walks every running process and used to cost ~15 ms per open.
    func orderedPIDs(frontmost: pid_t?, running: [pid_t], bundleIDs: [pid_t: String]) -> [pid_t] {
        let runningSet = Set(running)
        var result: [pid_t] = []
        var included = Set<pid_t>()
        result.reserveCapacity(running.count)

        func append(_ pid: pid_t) {
            guard runningSet.contains(pid), included.insert(pid).inserted else { return }
            result.append(pid)
        }

        if let frontmost {
            append(frontmost)
        }

        // Observed PID history is more accurate than bundle-ID history when
        // multiple instances of the same app are running.
        for pid in orderedPIDs {
            append(pid)
        }

        // Persisted bundle-ID MRU keeps the application order across launches.
        if included.count < runningSet.count {
            var pidsByBundleID: [String: [pid_t]] = [:]
            for pid in running {
                if let bundleID = bundleIDs[pid] {
                    pidsByBundleID[bundleID, default: []].append(pid)
                }
            }
            for bundleID in orderedBundleIDs {
                for pid in pidsByBundleID[bundleID] ?? [] {
                    append(pid)
                }
            }
        }

        for pid in running {
            append(pid)
        }
        return result
    }

    func reset() {
        orderedPIDs.removeAll()
        orderedBundleIDs.removeAll()
        defaults.removeObject(forKey: Self.defaultsKey)
    }
}
