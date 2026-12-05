import Foundation

/// Sprache der App. Englisch ist auf jedem Gerät der Standard; Deutsch lässt sich in der App wählen.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case german = "de"

    var id: String { rawValue }

    /// Name der Sprache in der Sprache selbst.
    var name: String { self == .english ? "English" : "Deutsch" }

    static let storageKey = "PolewardLanguage"

    /// Gewählte Sprache. Ohne gespeicherte Wahl gilt Englisch, unabhängig von der Sprache des Geräts.
    static var current: AppLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .english

    /// Wechselt die Sprache und merkt sie sich für den nächsten Start.
    static func choose(_ language: AppLanguage) {
        current = language
        UserDefaults.standard.set(language.rawValue, forKey: storageKey)
    }
}

/// Liefert den Text in der gewählten Sprache: zuerst Englisch, dann Deutsch.
func L(_ english: String, _ german: String) -> String {
    AppLanguage.current == .german ? german : english
}
