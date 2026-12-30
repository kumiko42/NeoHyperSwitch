import CoreGraphics
import Foundation

/// Remembers in which order individual windows had keyboard focus.
///
/// Pure value type: it is told what happened and when, and never talks to the
/// system itself. `FocusTracker` feeds it.
///
/// One user action usually produces several reports. Clicking a Chrome window
/// while Finder is active, for example, first activates Chrome (whose old
/// window may briefly look focused) and only then focuses the clicked window.
/// Recording both would put the wrong window in second place, which is exactly
/// where a quick ⌘Tab goes. Reports within `settleInterval` of an activation
/// therefore *replace* what was only guessed for it.
struct FocusHistory {
    struct Focus: Equatable {
        let windowID: CGWindowID
        let pid: pid_t
    }

    /// How long after an activation focus reports still belong to it.
    static let settleInterval: TimeInterval = 0.5
    /// How long a switch made by NeoHyperSwitch outranks what the system
    /// reports, because NSWorkspace lags behind WindowServer.
    static let switchGraceInterval: TimeInterval = 1.0

    private struct Activation {
        let pid: pid_t
        let time: TimeInterval
        /// The chosen window is known, not guessed from the window stack.
        let isExplicit: Bool
        /// The order that later reports about this activation start from. It
        /// leaves out a guessed window, but keeps one we switched to.
        var baseline: RecencyList<CGWindowID>
        /// The system has reported this activation as well.
        var isConfirmed = false
    }

    /// What a system report says about a switch of our own.
    enum Confirmation {
        /// It confirms the latest switch; nothing new.
        case current
        /// It confirms a switch that a newer one has replaced; ignore it.
        case outdated
    }

    private var windows = RecencyList<CGWindowID>(limit: 256)
    private var activation: Activation?
    /// The one before `activation`.
    private var previous: (pid: pid_t, time: TimeInterval)?
    /// Applications we switched to and left again before the system confirmed
    /// it, with the time of leaving. One outdated report of each may follow.
    private var superseded: [pid_t: TimeInterval] = [:]

    /// The window that has focus, as far as we know.
    private(set) var focused: Focus?

    /// Window IDs, most recently focused first. May contain closed windows.
    var order: [CGWindowID] { windows.elements }

    /// The application of the last recorded activation.
    var activePID: pid_t? { activation?.pid }

    /// Starts over from a front-to-back window list, the best available guess
    /// at how recently each window was used.
    mutating func seed(frontToBack ids: [CGWindowID]) {
        windows = RecencyList(limit: windows.limit, elements: ids)
        activation = nil
        previous = nil
        superseded = [:]
        focused = nil
    }

    // MARK: - Our own switches

    /// NeoHyperSwitch itself is switching to `focus`, away from `origin`.
    mutating func recordSwitch(to focus: Focus, from origin: CGWindowID?, at now: TimeInterval) {
        superseded = superseded.filter { now - $0.value < Self.switchGraceInterval }
        if isSwitching(at: now), let activation, !activation.isConfirmed, activation.pid != focus.pid {
            superseded[activation.pid] = now
        }
        superseded[focus.pid] = nil

        if let origin { windows.promote(origin) }
        windows.promote(focus.windowID)
        begin(Activation(pid: focus.pid, time: now, isExplicit: true, baseline: windows))
        focused = focus
    }

    /// Whether we switched just now and know better than the system reports.
    func isSwitching(at now: TimeInterval) -> Bool {
        guard let activation, activation.isExplicit else { return false }
        return now - activation.time < Self.switchGraceInterval
    }

    /// Call for every reported activation before `recordActivation`. Returns
    /// nil if it is not the echo of our own switch and has to be recorded.
    mutating func confirmSwitch(to pid: pid_t, at now: TimeInterval) -> Confirmation? {
        guard isSwitching(at: now) else { return nil }
        if pid == activePID {
            activation?.isConfirmed = true
            return .current
        }
        guard let leftAt = superseded.removeValue(forKey: pid) else { return nil }
        return now - leftAt < Self.switchGraceInterval ? .outdated : nil
    }

    /// The application that should count as frontmost, given what NSWorkspace
    /// says. Right after one of our switches NSWorkspace may still name the
    /// previous application; trusting it would break a fast double ⌘Tab.
    func frontmostPID(reported: pid_t?, at now: TimeInterval) -> pid_t? {
        isSwitching(at: now) ? activePID : reported
    }

    // MARK: - System reports

    /// An application became active. `frontWindow` is its topmost window, or
    /// nil if it has none.
    mutating func recordActivation(pid: pid_t, frontWindow: CGWindowID?, at now: TimeInterval) {
        if let activation, activation.pid == pid, !activation.isExplicit, now - activation.time < Self.settleInterval {
            windows = activation.baseline
        } else {
            begin(Activation(pid: pid, time: now, isExplicit: false, baseline: windows))
        }

        if let frontWindow {
            windows.promote(frontWindow)
            focused = Focus(windowID: frontWindow, pid: pid)
        } else {
            focused = nil
        }
    }

    /// An application moved focus to another of its windows at `time`, which
    /// may be a moment ago: resolving the window takes a round trip.
    mutating func recordFocusChange(to focus: Focus, at time: TimeInterval) {
        guard let activation else { return }
        if time < activation.time {
            // It happened before the latest activation, so it belongs behind
            // the window that has focus now. Anything older than that would
            // displace windows used since.
            guard let previous, previous.pid == focus.pid, time >= previous.time else { return }
            self.activation?.baseline.promote(focus.windowID)
            windows.promote(focus.windowID)
            if let focused { windows.promote(focused.windowID) }
            return
        }
        // Background applications may rearrange their windows; that is not use.
        guard activation.pid == focus.pid else { return }
        if time - activation.time < Self.settleInterval {
            windows = activation.baseline
        }
        windows.promote(focus.windowID)
        focused = focus
    }

    private mutating func begin(_ next: Activation) {
        previous = activation.map { ($0.pid, $0.time) }
        activation = next
    }
}
