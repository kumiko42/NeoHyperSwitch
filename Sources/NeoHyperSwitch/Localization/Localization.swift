import Foundation

/// The language of the menu and the windows.
enum AppLanguage: String, CaseIterable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case japanese = "ja"

    /// Where macOS itself keeps preferred languages, most preferred first.
    static let systemKey = "AppleLanguages"

    static let translations = allCases.filter { $0 != .system }

    /// Every language is listed under its own name, so that it can be found
    /// while the interface is in one the reader does not know.
    @MainActor var title: String {
        switch self {
        case .system: return tr("System Default")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        case .japanese: return "日本語"
        }
    }

    /// The translation to use when the user prefers `languages`.
    static func bestMatch(for languages: [String]) -> AppLanguage {
        Bundle.preferredLocalizations(from: translations.map(\.rawValue), forPreferences: languages)
            .first.flatMap(AppLanguage.init) ?? .english
    }
}

/// Looks up `Resources/<language>.lproj/Localizable.strings`. The English
/// text is the key, so a missing translation shows up in English.
///
/// Not `NSLocalizedString`: that keeps the language the app was launched in,
/// while Preferences can change it at any time.
@MainActor
private enum Translations {
    private static var current: (language: AppLanguage, table: [String: String])?

    static func text(for english: String) -> String {
        var language = AppSettings.shared.language
        if language == .system {
            language = .bestMatch(for: UserDefaults.standard.stringArray(forKey: AppLanguage.systemKey) ?? [])
        }
        if current?.language != language {
            current = (language, load(language))
        }
        return current?.table[english] ?? english
    }

    private static func load(_ language: AppLanguage) -> [String: String] {
        guard language != .english,
              let url = Bundle.main.url(
                  forResource: "Localizable", withExtension: "strings",
                  subdirectory: nil, localization: language.rawValue
              ),
              let table = NSDictionary(contentsOf: url) as? [String: String]
        else { return [:] }
        return table
    }
}

/// `english` in the language of the interface. Always pass a literal:
/// `LocalizationTests` collects them from the source to check that every
/// text is translated.
@MainActor
func tr(_ english: String) -> String {
    Translations.text(for: english)
}

/// The same for a text with `%@` placeholders.
@MainActor
func tr(_ english: String, _ arguments: String...) -> String {
    String(format: Translations.text(for: english), arguments: arguments)
}
