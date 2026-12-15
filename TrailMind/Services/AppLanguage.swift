import Foundation
import Observation

/// The language used by Wanderful's interface. It intentionally does not affect
/// route prompts or place names. New researched routes request native provider
/// instructions in this language; stored provider text is never translated.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case german = "de"
    case english = "en"

    var id: String { rawValue }

    var locale: Locale {
        Locale(identifier: rawValue)
    }

    var displayName: String {
        switch self {
        case .german: "Deutsch"
        case .english: "English"
        }
    }

    /// The interface language of a SwiftUI locale. The app sets the environment
    /// locale from the chosen language, so views without the controller can use it.
    init(interfaceLocale locale: Locale) {
        let identifier = locale.language.languageCode?.identifier ?? locale.identifier
        self = identifier.lowercased().hasPrefix("de") ? .german : .english
    }

    static var systemDefault: AppLanguage {
        AppLanguage(interfaceLocale: .autoupdatingCurrent)
    }
}

@Observable
final class AppLanguageController {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    static let storageKey = "wanderful.interfaceLanguage"
    static let didChooseLanguageStorageKey = "wanderful.didChooseInterfaceLanguage"

    private let defaults: UserDefaults
    private(set) var language: AppLanguage
    private(set) var hasChosenLanguage: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = AppLanguage(rawValue: defaults.string(forKey: Self.storageKey) ?? "")
            ?? .systemDefault
        self.hasChosenLanguage = defaults.bool(forKey: Self.didChooseLanguageStorageKey)
    }

    func select(_ language: AppLanguage) {
        defaults.set(language.rawValue, forKey: Self.storageKey)
        defaults.set(true, forKey: Self.didChooseLanguageStorageKey)
        self.language = language
        self.hasChosenLanguage = true
    }
}
