import Foundation
import PhareCore

/// Table unique : l'interrupteur des préférences de chaque fonction. « Masqué » veut dire « interrupteur éteint » ;
/// il n'y a pas de deuxième réglage. Écrire ici revient à cocher la case des préférences (mêmes clés, donc mêmes
/// réactions des fournisseurs : ils lisent `Prefs` et suivent `UserDefaults.didChangeNotification`).
enum FeatureSwitch {
    private static var d: UserDefaults { .standard }

    static func isEnabled(_ feature: Feature) -> Bool {
        switch feature {
        case .music: Prefs.showMusic
        case .agenda: Prefs.agenda || Prefs.reminders
        case .weather: Prefs.weather
        case .agents: Prefs.agentActivity
        case .macStats: Prefs.systemStats
        case .shelf: Prefs.shelf
        case .clipboard: Prefs.clipboardHistory
        case .shortcuts: Prefs.shortcutsInIsland
        }
    }

    static func setEnabled(_ enabled: Bool, for feature: Feature) {
        for key in keys(of: feature) { d.set(enabled, forKey: key) }
    }

    /// Les clés que l'interrupteur de la fonction écrit (l'agenda en a deux : réunions et rappels).
    private static func keys(of feature: Feature) -> [String] {
        switch feature {
        case .music: [Prefs.Key.showMusic]
        case .agenda: [Prefs.Key.agenda, Prefs.Key.reminders]
        case .weather: [Prefs.Key.weather]
        case .agents: [Prefs.Key.agentActivity]
        case .macStats: [Prefs.Key.systemStats]
        case .shelf: [Prefs.Key.shelf]
        case .clipboard: [Prefs.Key.clipboardHistory]
        case .shortcuts: [Prefs.Key.shortcutsInIsland]
        }
    }
}
