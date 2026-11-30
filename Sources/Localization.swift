import Foundation

/// UI language. `.system` follows macOS: Thai if Thai is the preferred language, otherwise English.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, th, en
    var id: String { rawValue }

    static let defaultsKey = "language"

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system
    }

    /// The language actually used (system resolved to th/en).
    static var resolved: AppLanguage {
        switch current {
        case .th, .en: return current
        case .system:
            return Locale.preferredLanguages.first?.hasPrefix("th") == true ? .th : .en
        }
    }

    /// Locale/calendar for dates: the system's own for `.system`,
    /// Gregorian for English, Buddhist Era for Thai.
    var locale: Locale {
        switch self {
        case .system: return .current
        case .th: return Locale(identifier: "th_TH")
        case .en: return Locale(identifier: "en_US")
        }
    }

    var calendar: Calendar {
        switch self {
        case .system: return .current
        case .th: return Calendar(identifier: .buddhist)
        case .en: return Calendar(identifier: .gregorian)
        }
    }

    /// Picker label, shown in its own language so it's findable either way.
    var label: String {
        switch self {
        case .system: return tr("ตามระบบ", "System")
        case .th: return "ไทย"
        case .en: return "English"
        }
    }
}

/// Pick the Thai or English text for the current language.
func tr(_ th: String, _ en: String) -> String {
    AppLanguage.resolved == .th ? th : en
}
