import Foundation

/// Keeps the switcher responsive even though it is a background accessory app
/// that sits idle almost all of the time.
///
/// macOS treats an `LSUIElement` app with no visible window as a prime App Nap
/// candidate: lower CPU priority, throttled I/O and coalesced timers. The first
/// ⌘Tab after a long idle period then has to wake a napping process. Three
/// layers avoid that:
///  1. `NSAppSleepDisabled` in Info.plist opts out of App Nap entirely;
///  2. a process-lifetime `.userInitiatedAllowingIdleSystemSleep` activity
///     (belt and braces, and it also disables automatic termination);
///  3. during a switcher session, a `.latencyCritical` activity so timers
///     (command-release polling, Shift repeat, reveal delay) fire on time.
/// The event-tap thread and the activation queue run at `.userInteractive`
/// QoS; the main thread already does. None of this keeps the Mac awake.
enum ProcessPriority {
    nonisolated(unsafe) private static var backgroundActivity: NSObjectProtocol?
    nonisolated(unsafe) private static var sessionActivity: NSObjectProtocol?

    @MainActor
    static func start() {
        guard backgroundActivity == nil else { return }
        backgroundActivity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep],
            reason: "NeoHyperSwitch intercepts ⌘Tab and must answer immediately"
        )
    }

    @MainActor
    static func beginInteractiveSession() {
        guard sessionActivity == nil else { return }
        sessionActivity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Window switcher session"
        )
    }

    @MainActor
    static func endInteractiveSession() {
        guard let activity = sessionActivity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        sessionActivity = nil
    }
}
