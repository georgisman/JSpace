import Foundation

enum AppLanguage: String, CaseIterable {
    case automatic, ru, en
    var english: Bool {
        switch self {
        case .automatic: return Locale.preferredLanguages.first?.hasPrefix("ru") != true
        case .ru: return false
        case .en: return true
        }
    }
    var locale: Locale { Locale(identifier: english ? "en_US" : "ru_RU") }
    static var saved: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: "interfaceLanguage") ?? "") ?? .automatic
    }
}

private final class LanguageState: @unchecked Sendable {
    private let lock = NSLock()
    private var en = AppLanguage.saved.english
    var english: Bool {
        get { lock.withLock { en } }
        set { lock.withLock { en = newValue } }
    }
}
private let state = LanguageState()
func useLanguage(_ language: AppLanguage) { state.english = language.english }
func tr(_ ru: String, _ en: String) -> String { state.english ? en : ru }

enum AppTheme: String, CaseIterable {
    case light, automatic, dark
    var title: String {
        switch self {
        case .light: return tr("Светлая", "Light")
        case .dark: return tr("Тёмная", "Dark")
        case .automatic: return tr("Как в macOS", "System")
        }
    }
    var symbol: String {
        switch self {
        case .light: return "sun.max"
        case .dark: return "moon"
        case .automatic: return "circle.lefthalf.filled"
        }
    }
}
