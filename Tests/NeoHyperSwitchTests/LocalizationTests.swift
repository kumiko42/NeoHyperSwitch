import Foundation
import Testing
@testable import NeoHyperSwitch

private let repository = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// Every literal passed to `tr`.
private func textsInSource() throws -> Set<String> {
    let sources = repository.appendingPathComponent("Sources")
    let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
    let call = #/\btr\(\s*"((?:[^"\\]|\\.)*)"/#
    var texts: Set<String> = []
    for case let file as URL in files where file.pathExtension == "swift" {
        for match in try String(contentsOf: file, encoding: .utf8).matches(of: call) {
            texts.insert(String(match.1))
        }
    }
    return texts
}

private func table(_ language: AppLanguage) throws -> [String: String] {
    let file = repository.appendingPathComponent("Resources/\(language.rawValue).lproj/Localizable.strings")
    return try #require(NSDictionary(contentsOf: file) as? [String: String])
}

@Suite struct LocalizationTests {
    @Test(arguments: [AppLanguage.simplifiedChinese, .japanese])
    func everyTextIsTranslated(language: AppLanguage) throws {
        let texts = try textsInSource()
        let translations = try table(language)
        #expect(texts.count > 80)
        #expect(texts.subtracting(translations.keys) == [], "missing in \(language.rawValue)")
        #expect(Set(translations.keys).subtracting(texts) == [], "no longer used")
        for (english, translation) in translations {
            #expect(!translation.isEmpty)
            #expect(
                english.components(separatedBy: "%@").count == translation.components(separatedBy: "%@").count,
                "placeholders differ: \(english)"
            )
        }
    }

    @Test(arguments: [
        (["zh-Hans-US", "en-US", "ja-US"], AppLanguage.simplifiedChinese),
        (["ja-JP"], .japanese),
        (["en-GB", "zh-Hans"], .english),
        (["fr-FR", "ja-JP"], .japanese),
        (["fr-FR"], .english),
        ([], .english)
    ])
    func followsTheSystemLanguage(preferred: [String], expected: AppLanguage) {
        #expect(AppLanguage.bestMatch(for: preferred) == expected)
    }
}
