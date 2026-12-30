import AppKit

/// Looks up applications by process ID and remembers them.
///
/// `NSRunningApplication(processIdentifier:)` asks LaunchServices every time,
/// which used to be the larger half of listing the windows. The objects keep
/// themselves up to date, so holding on to them is safe.
@MainActor
enum RunningApplications {
    private static var known: [pid_t: NSRunningApplication] = [:]

    static func application(for pid: pid_t) -> NSRunningApplication? {
        if let application = known[pid], !application.isTerminated { return application }
        guard let application = NSRunningApplication(processIdentifier: pid), !application.isTerminated else {
            known[pid] = nil
            return nil
        }
        if known.count >= 256 {
            known = known.filter { !$0.value.isTerminated }
        }
        known[pid] = application
        return application
    }
}
