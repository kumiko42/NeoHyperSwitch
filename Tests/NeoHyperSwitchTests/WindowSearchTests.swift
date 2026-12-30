import CoreGraphics
import Testing
@testable import NeoHyperSwitch

private func window(_ id: CGWindowID, _ app: String, _ title: String = "", bundleID: String = "com.example.app") -> WindowInfo {
    WindowInfo(
        id: id, pid: pid_t(id), appName: app, bundleID: bundleID, title: title,
        frame: CGRect(x: 0, y: 0, width: 800, height: 600),
        isOnScreen: true, isMinimized: false, isFloating: false, zIndex: Int(id), sharingState: 1
    )
}

private let windows = [
    window(0, "Claude", "窗口切换顺序问题", bundleID: "com.anthropic.claudefordesktop"),
    window(1, "Google Chrome", "MyInbox - Google Chrome", bundleID: "com.google.Chrome"),
    window(2, "微信", "微信", bundleID: "com.tencent.xinWeChat"),
    window(3, "访达", "下载", bundleID: "com.apple.finder"),
    window(4, "网易云音乐", "网易云音乐", bundleID: "com.netease.163music"),
    window(5, "Google Chrome", "招商银行 - 首页", bundleID: "com.google.Chrome"),
    window(6, "Steam Helper", "Steam", bundleID: "com.valvesoftware.steam.helper"),
    window(7, "备忘录", "2026 计划", bundleID: "com.apple.Notes"),
    window(8, "カレンダー", "12月", bundleID: "com.apple.iCal")
]

/// Types letter by letter, like the keyboard does.
private func find(_ letters: String, in windows: [WindowInfo] = windows, current: CGWindowID? = nil) -> CGWindowID? {
    var search = WindowSearch(windows: windows, currentID: current)
    var selected: Int?
    for (index, letter) in letters.enumerated() {
        guard let next = search.type(String(letter), selected: selected ?? 0, at: Double(index) * 0.2) else { return nil }
        selected = next
    }
    return selected.map { windows[$0].id }
}

@Suite struct WindowSearchTests {
    @Test(arguments: [
        ("w", 2), ("wx", 2), ("weixin", 2), ("WX", 2),
        ("fd", 3), ("fangda", 3),
        ("wyy", 4), ("yinyue", 4), ("wyyyy", 4),
        ("bwl", 7), ("steam", 6), ("s", 6),
        ("g", 1), ("gc", 1), ("chr", 1), ("googlechrome", 1),
        ("zsyh", 5), ("yinhang", 5), ("ckqh", 0), ("cl", 0),
        ("wechat", 2), ("chat", 2), ("finder", 3), ("notes", 7), ("inbox", 1), ("2026", 7), ("jihua", 7), ("kare", 8)
    ] as [(String, CGWindowID)])
    func findsWindow(letters: String, expected: CGWindowID) {
        #expect(find(letters) == expected)
    }

    /// The reported problem: every identifier contains "com", so common
    /// letters always selected the first window of the list.
    @Test func ignoresTheStartOfIdentifiers() {
        #expect(find("com") == nil)
        #expect(find("m", in: [window(1, "Claude"), window(2, "Mail")]) == 2)
        #expect(find("o", in: [window(1, "Claude"), window(2, "Mail")]) == nil)
    }

    @Test func prefersAnotherWindowOverTheCurrentOne() {
        #expect(find("gc", current: 1) == 5)
        #expect(find("wx", current: 2) == 2)
    }

    @Test func repeatingALetterGoesThroughTheMatches() {
        var search = WindowSearch(windows: windows, currentID: nil)
        let first = search.type("g", selected: 0, at: 0)
        #expect(first == 1)
        let second = search.type("g", selected: 1, at: 0.2)
        #expect(second == 5)
        let third = search.type("g", selected: 5, at: 0.4)
        #expect(third == 1)
    }

    /// Reported: `q` went to QQ, but `k` right after it only beeped.
    @Test func aLetterThatDoesNotFitStartsANewSearch() {
        let windows = [window(1, "Claude"), window(2, "QQ"), window(3, "Kazumi"), window(4, "Google Chrome")]
        var search = WindowSearch(windows: windows, currentID: 1)
        #expect(search.type("q", selected: 0, at: 0) == 1)
        #expect(search.type("k", selected: 1, at: 0.2) == 2)
        #expect(search.type("g", selected: 2, at: 0.4) == 3)
        #expect(search.type("c", selected: 3, at: 0.6) == 3)
        #expect(search.type("q", selected: 3, at: 0.8) == 1)
        #expect(search.type("q", selected: 1, at: 1.0) == 1)
    }

    @Test func aLetterThatMatchesNothingIsForgotten() {
        var search = WindowSearch(windows: windows, currentID: nil)
        _ = search.type("w", selected: 0, at: 0)
        #expect(search.type("v", selected: 2, at: 0.2) == nil)
        #expect(search.type("y", selected: 2, at: 0.4) == 4)
    }

    @Test func startsOverAfterAPauseAndDeletes() {
        var search = WindowSearch(windows: windows, currentID: nil)
        _ = search.type("w", selected: 0, at: 0)
        #expect(search.type("f", selected: 2, at: 5) == 3)
        #expect(search.typed == "f")
        _ = search.type("d", selected: 3, at: 5.2)
        #expect(search.deleteLast(at: 5.4) == 3)
        #expect(search.typed == "f")
        #expect(search.deleteLast(at: 5.6) == nil)
        #expect(search.deleteLast(at: 5.8) == nil)
    }

    @MainActor @Test func lettersComeFromTheKeyNotTheInputMethod() {
        // Key codes 13 and 7 are W and X on every QWERTY layout, 18 is 1.
        #expect(KeyboardLayout.text(for: 13, shift: false).count == 1)
        #expect(KeyboardLayout.text(for: 18, shift: false).count == 1)
    }
}
