import CoreGraphics

/// How the switcher arranges its cards.
enum WindowSortMode: Int, CaseIterable, Sendable {
    /// Every window stands on its own, most recently used first.
    case recentWindows = 0
    /// Windows of one application stay together, most recent application first.
    case groupedByApp = 1

    @MainActor var title: String {
        switch self {
        case .recentWindows: return tr("Most recent window")
        case .groupedByApp: return tr("App (grouped)")
        }
    }
}

/// The ordered window list for one switcher session.
struct WindowSnapshot {
    var windows: [WindowInfo] = []
    /// The window the user is in now, if it is listed.
    var currentID: CGWindowID?
    /// The window used before it: the target of a quick ⌘Tab.
    var previousID: CGWindowID?

    /// The card that is selected when the switcher opens.
    func initialIndex(backwards: Bool) -> Int {
        guard windows.count > 1 else { return 0 }
        if backwards { return windows.count - 1 }
        return windows.firstIndex { $0.id == previousID } ?? 0
    }
}

/// Decides the order of the cards. Pure functions, no system calls.
enum WindowOrdering {
    /// What is known about recent use when the switcher opens.
    struct Context {
        /// Window IDs, most recently focused first.
        var focusOrder: [CGWindowID] = []
        /// The window known to have focus; nil if that can only be guessed.
        var focused: FocusHistory.Focus?
        /// nil means unknown: the topmost window then counts as current.
        var frontmostPID: pid_t?
        /// Bundle IDs, most recently active first. Persisted across launches,
        /// it ranks windows that have not had focus since we started.
        var appOrder: [String] = []
    }

    struct Options {
        var mode: WindowSortMode = .recentWindows
        /// Only list windows that touch this Quartz-coordinate rectangle.
        var screenFrame: CGRect?
        /// Only list windows of the frontmost application (⌘`).
        var frontmostAppOnly = false
    }

    /// `windows` must be in front-to-back order.
    static func arrange(_ windows: [WindowInfo], context: Context, options: Options) -> WindowSnapshot {
        // The current window is determined before the screen filter: if it is
        // on another display, the quick ⌘Tab target is the first card here.
        let current = currentWindow(in: windows, context: context)
        var ordered = sortedByRecency(windows, context: context)
        if let current, let index = ordered.firstIndex(where: { $0.id == current.id }), index > 0 {
            ordered.insert(ordered.remove(at: index), at: 0)
        }

        if options.frontmostAppOnly, let pid = current?.pid ?? context.frontmostPID ?? ordered.first?.pid {
            ordered.removeAll { $0.pid != pid }
        }
        if let screenFrame = options.screenFrame {
            ordered.removeAll { !$0.frame.intersects(screenFrame) }
        }

        let previous = ordered.first { $0.id != current?.id }
        return WindowSnapshot(
            windows: options.mode == .groupedByApp ? groupedByApp(ordered) : ordered,
            currentID: ordered.contains { $0.id == current?.id } ? current?.id : nil,
            previousID: previous?.id
        )
    }

    private static func currentWindow(in windows: [WindowInfo], context: Context) -> WindowInfo? {
        guard let frontmostPID = context.frontmostPID else {
            return topmost(of: windows)
        }
        if let focused = context.focused, focused.pid == frontmostPID,
           let window = windows.first(where: { $0.id == focused.windowID && !$0.isMinimized }) {
            return window
        }
        return topmost(of: windows.filter { $0.pid == frontmostPID })
    }

    /// Floating panels are always stacked above the window being worked in,
    /// so they only count when there is nothing else.
    private static func topmost(of windows: [WindowInfo]) -> WindowInfo? {
        let onScreen = windows.filter(\.isOnScreen)
        return onScreen.first { !$0.isFloating } ?? onScreen.first
    }

    /// Windows that had focus come first, by recency. The others follow:
    /// visible ones first, then by application recency, then front to back.
    /// Minimized windows were put away on purpose, so they always come last
    /// and a quick ⌘Tab does not bring them back.
    private static func sortedByRecency(_ windows: [WindowInfo], context: Context) -> [WindowInfo] {
        let focusRank = ranks(context.focusOrder)
        let appRank = ranks(context.appOrder)
        func key(_ window: WindowInfo) -> (Int, Int, Int, Int, Int) {
            let away = window.isMinimized ? 1 : 0
            if let rank = focusRank[window.id] { return (away, 0, rank, 0, 0) }
            let app = window.bundleID.flatMap { appRank[$0] } ?? .max
            return (away, 1, window.isOnScreen ? 0 : 1, app, window.zIndex)
        }
        return windows
            .map { (key: key($0), window: $0) }
            .sorted { $0.key < $1.key }
            .map(\.window)
    }

    /// Collects each application's windows at the position of its first one.
    private static func groupedByApp(_ windows: [WindowInfo]) -> [WindowInfo] {
        var pids: [pid_t] = []
        var groups: [pid_t: [WindowInfo]] = [:]
        for window in windows {
            if groups[window.pid] == nil { pids.append(window.pid) }
            groups[window.pid, default: []].append(window)
        }
        return pids.flatMap { groups[$0] ?? [] }
    }

    private static func ranks<ID: Hashable>(_ order: [ID]) -> [ID: Int] {
        Dictionary(zip(order, order.indices), uniquingKeysWith: min)
    }
}
