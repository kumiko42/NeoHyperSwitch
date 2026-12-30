import CoreGraphics
import Testing
@testable import NeoHyperSwitch

private let chrome: pid_t = 100
private let finder: pid_t = 200
private let mail: pid_t = 300

/// `windows` are listed front to back, like CGWindowList does.
private func window(
    _ id: CGWindowID, _ pid: pid_t, z: Int = 0, onScreen: Bool = true, minimized: Bool = false,
    floating: Bool = false, x: CGFloat = 0
) -> WindowInfo {
    WindowInfo(
        id: id, pid: pid, appName: "app\(pid)", bundleID: "app.\(pid)", title: "window \(id)",
        frame: CGRect(x: x, y: 0, width: 800, height: 600),
        isOnScreen: onScreen && !minimized, isMinimized: minimized, isFloating: floating, zIndex: z, sharingState: 1
    )
}

private func arrange(
    _ windows: [WindowInfo],
    order: [CGWindowID],
    frontmost: pid_t?,
    appOrder: [String] = [],
    _ options: WindowOrdering.Options = .init()
) -> WindowSnapshot {
    let focused = order.first.flatMap { id in
        windows.first { $0.id == id }.map { FocusHistory.Focus(windowID: id, pid: $0.pid) }
    }
    return WindowOrdering.arrange(
        windows,
        context: .init(focusOrder: order, focused: focused, frontmostPID: frontmost, appOrder: appOrder),
        options: options
    )
}

private func ids(_ snapshot: WindowSnapshot) -> [CGWindowID] { snapshot.windows.map(\.id) }

private func quickSwitchTarget(_ snapshot: WindowSnapshot) -> CGWindowID {
    snapshot.windows[snapshot.initialIndex(backwards: false)].id
}

@Suite struct WindowOrderingTests {
    /// The reported bug: two Chrome windows, the user came from Finder.
    @Test(arguments: WindowSortMode.allCases)
    func quickSwitchReturnsToPreviousAppNotToSiblingWindow(mode: WindowSortMode) {
        let windows = [window(1, chrome, z: 0), window(2, chrome, z: 1), window(3, finder, z: 2)]
        let snapshot = arrange(windows, order: [1, 3, 2], frontmost: chrome, .init(mode: mode))
        #expect(quickSwitchTarget(snapshot) == 3)
    }

    @Test(arguments: WindowSortMode.allCases)
    func quickSwitchReturnsToSiblingWindowIfThatWasUsedLast(mode: WindowSortMode) {
        let windows = [window(1, chrome), window(2, chrome, z: 1), window(3, finder, z: 2)]
        #expect(quickSwitchTarget(arrange(windows, order: [1, 2, 3], frontmost: chrome, .init(mode: mode))) == 2)
    }

    @Test func modesArrangeCardsDifferently() {
        let windows = [
            window(1, chrome, z: 0), window(3, finder, z: 1), window(2, chrome, z: 2), window(4, mail, z: 3)
        ]
        let order: [CGWindowID] = [1, 3, 2, 4]
        #expect(ids(arrange(windows, order: order, frontmost: chrome)) == [1, 3, 2, 4])
        #expect(ids(arrange(windows, order: order, frontmost: chrome, .init(mode: .groupedByApp))) == [1, 2, 3, 4])
    }

    @Test func unknownWindowsFollowVisibleFirstThenByAppThenByStack() {
        let windows = [
            window(1, chrome, z: 0), window(5, finder, z: 1), window(6, mail, z: 2),
            window(7, mail, z: 3, onScreen: false), window(8, mail, z: 4)
        ]
        let snapshot = arrange(windows, order: [1], frontmost: chrome, appOrder: ["app.300", "app.200"])
        #expect(ids(snapshot) == [1, 6, 8, 5, 7])
    }

    @Test func frontmostAppWithoutWindowsSelectsTheMostRecentWindow() {
        let windows = [window(1, chrome), window(3, finder, z: 1)]
        let snapshot = arrange(windows, order: [3, 1], frontmost: mail)
        #expect(snapshot.currentID == nil)
        #expect(snapshot.initialIndex(backwards: false) == 0)
        #expect(quickSwitchTarget(snapshot) == 3)
    }

    @Test func currentWindowOnAnotherDisplaySelectsTheFirstCard() {
        let windows = [window(1, chrome, x: 5000), window(2, chrome, z: 1), window(3, finder, z: 2)]
        let snapshot = arrange(
            windows, order: [1, 3, 2], frontmost: chrome,
            .init(screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956))
        )
        #expect(ids(snapshot) == [3, 2])
        #expect(quickSwitchTarget(snapshot) == 3)
    }

    @Test func missedActivationFallsBackToTheTopmostNormalWindow() {
        let windows = [
            window(9, finder, z: 0, floating: true), window(3, finder, z: 1), window(1, chrome, z: 2)
        ]
        let snapshot = arrange(windows, order: [1, 3, 9], frontmost: finder)
        #expect(snapshot.currentID == 3)
        #expect(quickSwitchTarget(snapshot) == 1)
    }

    @Test func unknownFrontmostAppTreatsTheTopmostWindowAsCurrent() {
        let windows = [window(1, chrome), window(3, finder, z: 1)]
        #expect(arrange(windows, order: [], frontmost: nil).currentID == 1)
    }

    @Test func currentAppShortcutListsOnlyItsWindowsByRecency() {
        let windows = [window(1, chrome), window(2, chrome, z: 1), window(3, finder, z: 2), window(4, chrome, z: 3)]
        let snapshot = arrange(windows, order: [1, 3, 4, 2], frontmost: chrome, .init(frontmostAppOnly: true))
        #expect(ids(snapshot) == [1, 4, 2])
        #expect(quickSwitchTarget(snapshot) == 4)
    }

    @Test func currentAppShortcutNeverListsOtherApps() {
        let windows = [window(1, chrome, onScreen: false), window(3, finder, z: 1, onScreen: false)]
        #expect(ids(arrange(windows, order: [3, 1], frontmost: nil, .init(frontmostAppOnly: true))) == [3])
    }

    @Test func currentAppShortcutIsEmptyWithoutWindows() {
        let snapshot = arrange([window(1, chrome)], order: [1], frontmost: mail, .init(frontmostAppOnly: true))
        #expect(snapshot.windows.isEmpty)
        #expect(snapshot.initialIndex(backwards: false) == 0)
    }

    @Test func backwardsStartsAtTheEnd() {
        let windows = [window(1, chrome), window(2, chrome, z: 1), window(3, finder, z: 2)]
        #expect(arrange(windows, order: [1, 3, 2], frontmost: chrome).initialIndex(backwards: true) == 2)
        #expect(arrange([windows[0]], order: [1], frontmost: chrome).initialIndex(backwards: true) == 0)
    }

    // MARK: - Minimized windows and overlays

    @Test(arguments: WindowSortMode.allCases)
    func minimizedWindowsComeLastAndQuickSwitchSkipsThem(mode: WindowSortMode) {
        let windows = [
            window(1, chrome), window(2, mail, z: 1, minimized: true), window(3, finder, z: 2), window(4, finder, z: 3)
        ]
        // Mail was used right before it was minimized.
        let snapshot = arrange(windows, order: [1, 2, 3], frontmost: chrome, .init(mode: mode))
        #expect(ids(snapshot) == [1, 3, 4, 2])
        #expect(quickSwitchTarget(snapshot) == 3)
    }

    /// The application stays frontmost after its only window is minimized.
    @Test func windowThatWasJustMinimizedIsNotCurrent() {
        let windows = [window(1, chrome, minimized: true), window(3, finder, z: 1), window(4, mail, z: 2)]
        let snapshot = arrange(windows, order: [1, 3, 4], frontmost: chrome)
        #expect(snapshot.currentID == nil)
        #expect(ids(snapshot) == [3, 4, 1])
        #expect(quickSwitchTarget(snapshot) == 3)
    }

    @Test func onlyMinimizedWindowsLeftCanStillBeReached() {
        let windows = [window(1, chrome), window(2, chrome, z: 1, minimized: true)]
        #expect(quickSwitchTarget(arrange(windows, order: [1, 2], frontmost: chrome)) == 2)
    }

    @Test func overlayOnTopOfEverythingIsNeverCurrent() {
        let windows = [window(9, mail, floating: true), window(1, chrome, z: 1), window(3, finder, z: 2)]
        #expect(arrange(windows, order: [], frontmost: nil).currentID == 1)
    }
}
