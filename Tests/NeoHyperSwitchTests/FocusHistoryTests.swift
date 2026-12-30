import CoreGraphics
import Testing
@testable import NeoHyperSwitch

private let chrome: pid_t = 100
private let finder: pid_t = 200

private func focus(_ id: CGWindowID, _ pid: pid_t) -> FocusHistory.Focus {
    FocusHistory.Focus(windowID: id, pid: pid)
}

@Suite struct FocusHistoryTests {
    /// Chrome 1 → Finder 3 → back → … must toggle between those two.
    @Test func repeatedSwitchesToggleBetweenTwoWindows() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 2, 3])
        history.recordSwitch(to: focus(3, finder), from: 1, at: 10)
        #expect(history.order == [3, 1, 2])
        history.recordSwitch(to: focus(1, chrome), from: 3, at: 20)
        #expect(history.order == [1, 3, 2])
        history.recordSwitch(to: focus(3, finder), from: 1, at: 20.1)
        #expect(history.order == [3, 1, 2])
    }

    /// The Dock raises every window of an app; only one of them was used.
    @Test func activationRecordsOneWindow() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 10)
        #expect(history.order == [1, 3, 2])
    }

    /// Clicking Chrome 2 from Finder briefly reports Chrome 1 as focused.
    @Test func wrongGuessDuringActivationLeavesNoTrace() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 10)
        history.recordFocusChange(to: focus(2, chrome), at: 10.1)
        #expect(history.order == [2, 3, 1])
        #expect(history.focused == focus(2, chrome))
    }

    @Test func activationReportedTwiceIsRefined() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 10)
        history.recordActivation(pid: chrome, frontWindow: 2, at: 10.05)
        #expect(history.order == [2, 3, 1])
    }

    @Test func switchingWindowsInsideAnAppIsRecorded() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 2, 4, 3])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 10)
        history.recordFocusChange(to: focus(2, chrome), at: 12)
        history.recordFocusChange(to: focus(4, chrome), at: 14)
        #expect(history.order == [4, 2, 1, 3])
    }

    @Test func systemConfirmationDoesNotOverrideOurOwnSwitch() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordSwitch(to: focus(2, chrome), from: 3, at: 10)
        #expect(history.confirmSwitch(to: chrome, at: 10.05) == .current)
        #expect(history.order == [2, 3, 1])
        #expect(history.focused == focus(2, chrome))
    }

    @Test func lateReportFromPreviousAppIsIgnored() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 2, 3])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 10)
        history.recordSwitch(to: focus(3, finder), from: 1, at: 12)
        history.recordFocusChange(to: focus(2, chrome), at: 12.1)
        #expect(history.order == [3, 1, 2])
    }

    /// ⌘Tab to Chrome 1, then click Chrome 2 right away.
    @Test func focusChangeRightAfterOurSwitchKeepsTheSwitch() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordSwitch(to: focus(1, chrome), from: 3, at: 10)
        history.recordFocusChange(to: focus(2, chrome), at: 10.3)
        #expect(history.order == [2, 1, 3])
    }

    /// The app briefly focuses its old window before the one we asked for.
    @Test func transientFocusDuringOurSwitchLeavesNoTrace() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordSwitch(to: focus(2, chrome), from: 3, at: 10)
        history.recordFocusChange(to: focus(1, chrome), at: 10.05)
        history.recordFocusChange(to: focus(2, chrome), at: 10.1)
        #expect(history.order == [2, 3, 1])
    }

    /// Finder → Chrome → Finder within a second: Chrome's confirmation is late.
    @Test func outdatedConfirmationDoesNotCancelANewerSwitch() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordSwitch(to: focus(1, chrome), from: 3, at: 10)
        history.recordSwitch(to: focus(3, finder), from: 1, at: 10.2)
        #expect(history.confirmSwitch(to: chrome, at: 10.25) == .outdated)
        #expect(history.order == [3, 1, 2])
        #expect(history.frontmostPID(reported: chrome, at: 10.3) == finder)
        // Only one echo is expected; the next report is the user.
        #expect(history.confirmSwitch(to: chrome, at: 10.6) == nil)
    }

    /// Both switches were confirmed, so another activation is a real click.
    @Test func clickRightAfterTwoConfirmedSwitchesIsRecorded() {
        var history = FocusHistory()
        history.seed(frontToBack: [3, 1, 2])
        history.recordSwitch(to: focus(1, chrome), from: 3, at: 10)
        #expect(history.confirmSwitch(to: chrome, at: 10.05) == .current)
        history.recordSwitch(to: focus(3, finder), from: 1, at: 10.3)
        #expect(history.confirmSwitch(to: finder, at: 10.35) == .current)
        #expect(history.confirmSwitch(to: chrome, at: 10.8) == nil)
        history.recordActivation(pid: chrome, frontWindow: 2, at: 10.8)
        #expect(history.order == [2, 3, 1])
        #expect(history.frontmostPID(reported: chrome, at: 10.85) == chrome)
    }

    /// Click Chrome 2, then Finder before Chrome's report was resolved.
    @Test func focusChangeFromBeforeTheActivationGoesBehindTheCurrentWindow() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 2, 3])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 5)
        history.recordActivation(pid: finder, frontWindow: 3, at: 10)
        history.recordFocusChange(to: focus(2, chrome), at: 9.99)
        #expect(history.order == [3, 2, 1])
        #expect(history.focused == focus(3, finder))
    }

    @Test func veryLateFocusChangeDoesNotDisplaceNewerWindows() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 2, 3, 4])
        history.recordActivation(pid: chrome, frontWindow: 1, at: 5)
        history.recordActivation(pid: finder, frontWindow: 3, at: 10)
        history.recordActivation(pid: 300, frontWindow: 4, at: 11)
        history.recordFocusChange(to: focus(2, chrome), at: 9.99)
        #expect(history.order == [4, 3, 1, 2])
    }

    @Test func originOfASwitchIsRecordedEvenIfItWasMissed() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 3])
        history.recordSwitch(to: focus(3, finder), from: 7, at: 10)
        #expect(history.order == [3, 7, 1])
    }

    @Test func ownSwitchOutranksLaggingFrontmostAppBriefly() {
        var history = FocusHistory()
        history.recordSwitch(to: focus(3, finder), from: 1, at: 10)
        #expect(history.frontmostPID(reported: chrome, at: 10.1) == finder)
        #expect(history.frontmostPID(reported: chrome, at: 12) == chrome)
    }

    @Test func appWithoutWindowsHasNoFocusedWindow() {
        var history = FocusHistory()
        history.seed(frontToBack: [1, 2])
        history.recordActivation(pid: finder, frontWindow: nil, at: 10)
        #expect(history.focused == nil)
        #expect(history.order == [1, 2])
    }
}

@Suite struct RecencyListTests {
    @Test func promotesWithoutDuplicatesAndStaysBounded() {
        var list = RecencyList(limit: 3, elements: ["a", "b", "a", "c", "d"])
        #expect(list.elements == ["a", "b", "c"])
        list.promote("c")
        #expect(list.elements == ["c", "a", "b"])
        list.promote("d")
        #expect(list.elements == ["d", "c", "a"])
    }
}
