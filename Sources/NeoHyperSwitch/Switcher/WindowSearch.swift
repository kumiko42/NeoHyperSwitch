import CoreGraphics
import Foundation

/// Type-to-select: finds the window that the typed letters stand for.
///
/// Letters match from the beginning of any word, or the initials of words.
/// Chinese counts by its pinyin, so both `wx` and `weixin` find 微信; `gc`
/// and `chrome` find Google Chrome. If some letters match, so does every
/// shorter beginning of them, or typing would get stuck half way. Pure logic,
/// no system calls.
struct WindowSearch {
    /// After a pause, typing starts a new search.
    static let pause: TimeInterval = 1.2

    private(set) var typed = ""
    private var lastKeyTime = -TimeInterval.infinity
    private let candidates: [Candidate]
    private let currentIndex: Int?

    init(windows: [WindowInfo], currentID: CGWindowID?) {
        candidates = windows.map(Candidate.init)
        currentIndex = windows.firstIndex { $0.id == currentID }
    }

    /// The window to select after typing `text`, or nil if nothing matches.
    /// Letters that do not continue the search start a new one, so `q` and
    /// then `k` goes to QQ and on to Kazumi without waiting. Repeating a
    /// letter moves on to its next match.
    mutating func type(_ text: String, selected: Int, at time: TimeInterval) -> Int? {
        if time - lastKeyTime > Self.pause { typed = "" }
        lastKeyTime = time
        let new = Name.letters(in: text)
        let longer = typed + new
        guard !longer.isEmpty else { return nil }

        if let best = matches(for: longer).first {
            typed = longer
            return best
        }
        let matches = matches(for: new)
        guard !matches.isEmpty else { return nil }
        let isRepeated = Set(longer).count == 1
        typed = new
        guard isRepeated, let position = matches.firstIndex(of: selected) else { return matches[0] }
        return matches[(position + 1) % matches.count]
    }

    mutating func deleteLast(at time: TimeInterval) -> Int? {
        lastKeyTime = time
        guard !typed.isEmpty else { return nil }
        typed.removeLast()
        return matches(for: typed).first
    }

    /// Best match first; equally good ones in the order of the list, except
    /// that the window the user is in already comes last.
    private func matches(for letters: String) -> [Int] {
        guard !letters.isEmpty else { return [] }
        return candidates.indices
            .compactMap { index in
                candidates[index].rank(of: letters).map { (rank: $0, isCurrent: index == currentIndex ? 1 : 0, index: index) }
            }
            .sorted { ($0.rank, $0.isCurrent, $0.index) < ($1.rank, $1.isCurrent, $1.index) }
            .map(\.index)
    }
}

/// The searchable names of one window.
private struct Candidate {
    private let app: Name
    private let title: Name
    /// What follows the developer in the bundle identifier. Finds 微信
    /// (com.tencent.xinWeChat) and 访达 (com.apple.finder) in English.
    private let product: Name

    init(_ window: WindowInfo) {
        app = Name(window.appName)
        title = Name(String(window.title.prefix(80)))
        product = Name(window.bundleID?.split(separator: ".").dropFirst(2).joined(separator: " ") ?? "")
    }

    /// Lower is better, nil is no match.
    func rank(of letters: String) -> Int? {
        if app.starts(with: letters) { return 0 }
        if app.hasWord(startingWith: letters) { return 1 }
        if title.starts(with: letters) { return 2 }
        if title.hasWord(startingWith: letters) { return 3 }
        if product.hasWord(startingWith: letters) { return 4 }
        return nil
    }
}

/// A text as it can be typed on a Latin keyboard.
private struct Name {
    private let words: [String]
    private let initials: String

    init(_ text: String) {
        words = Self.romanized(text)
            .replacing(#/(\p{Ll})(\p{Lu})/#) { "\($0.1) \($0.2)" } // GitHub → Git Hub
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
        initials = String(words.compactMap(\.first))
    }

    func starts(with letters: String) -> Bool {
        initials.hasPrefix(letters) || words.joined().hasPrefix(letters)
    }

    func hasWord(startingWith letters: String) -> Bool {
        initials.contains(letters)
            || words.indices.contains { words[$0...].joined().hasPrefix(letters) }
    }

    static func letters(in text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Characters the system reads differently from how they are said in the
    /// names of apps, with a homophone that comes out right.
    private static let readings = ["音乐": "音月", "银行": "银航", "行情": "航情", "长": "常"]

    private static func romanized(_ text: String) -> String {
        guard !text.utf8.allSatisfy({ $0 < 0x80 }) else { return text }
        let corrected = readings.reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
        let result = NSMutableString(string: corrected)
        CFStringTransform(result, nil, kCFStringTransformMandarinLatin, false)
        CFStringTransform(result, nil, kCFStringTransformToLatin, false)
        CFStringTransform(result, nil, kCFStringTransformStripDiacritics, false)
        return result as String
    }
}
