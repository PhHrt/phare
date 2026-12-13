import Foundation

/// Une fonction de Phare : elle vit à un seul endroit, dans l'île ou dans le tiroir (ou nulle part si elle est
/// masquée par son interrupteur des préférences, qui reste l'unique source de vérité de « masqué »).
public enum Feature: String, Codable, CaseIterable, Sendable {
    case music, agenda, weather, agents, macStats, shelf, clipboard, shortcuts

    public var label: String {
        switch self {
        case .music: String(localized: "Musique")
        case .agenda: String(localized: "Agenda et rappels")
        case .weather: String(localized: "Météo")
        case .agents: String(localized: "Agents de code")
        case .macStats: String(localized: "Mesures du Mac")
        case .shelf: String(localized: "Étagère")
        case .clipboard: String(localized: "Presse-papiers")
        case .shortcuts: String(localized: "Raccourcis")
        }
    }

    /// Où la fonction peut vivre.
    public var allowedPlacements: [Placement] {
        switch self {
        case .music, .weather, .shortcuts: [.island]
        case .agenda, .agents, .macStats, .shelf, .clipboard: [.island, .drawer]
        }
    }

    /// Placement choisi tant que l'utilisateur n'a rien décidé (défauts neutres).
    public var defaultPlacement: Placement {
        switch self {
        case .music, .agenda, .weather, .agents, .shortcuts: .island
        case .macStats, .shelf, .clipboard: .drawer
        }
    }
}

/// L'endroit où une fonction vit. « Masqué » n'en fait pas partie : c'est l'interrupteur de la fonction.
public enum Placement: String, Codable, CaseIterable, Sendable {
    case island, drawer

    public var label: String {
        switch self {
        case .island: String(localized: "Île")
        case .drawer: String(localized: "Tiroir")
        }
    }
}
