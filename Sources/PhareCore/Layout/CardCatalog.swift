import Foundation

/// Les cartes que l'Aperçu du tiroir peut montrer.
public enum DrawerCardKind: String, Codable, CaseIterable, Sendable {
    case cpu, memory, battery, network, today, agents, quota, shelf, clipboard

    public var label: String {
        switch self {
        case .cpu: String(localized: "Processeur")
        case .memory: String(localized: "Mémoire")
        case .battery: String(localized: "Batterie")
        case .network: String(localized: "Réseau")
        case .today: String(localized: "Aujourd'hui")
        case .agents: String(localized: "Agents")
        case .quota: String(localized: "Quota Claude")
        case .shelf: String(localized: "Étagère")
        case .clipboard: String(localized: "Presse-papiers")
        }
    }
}

/// Ce qu'on sait de chaque carte : sa fonction, les tailles qu'elle accepte, sa taille d'origine.
public enum CardCatalog {
    /// La fonction dont la carte dépend : elle n'apparaît que si cette fonction est dans le tiroir et activée.
    public static func feature(of kind: DrawerCardKind) -> Feature {
        switch kind {
        case .cpu, .memory, .battery, .network: .macStats
        case .today: .agenda
        case .agents, .quota: .agents
        case .shelf: .shelf
        case .clipboard: .clipboard
        }
    }

    public static func allowedSizes(of kind: DrawerCardKind) -> [DrawerCardSize] {
        switch kind {
        case .cpu, .memory, .battery, .network: [.small]
        case .quota: [.small, .wide]
        case .today, .agents, .shelf, .clipboard: [.wide]
        }
    }

    public static func defaultSize(of kind: DrawerCardKind) -> DrawerCardSize {
        switch kind {
        case .cpu, .memory, .battery, .network: .small
        case .today, .agents, .quota, .shelf, .clipboard: .wide
        }
    }

    /// Les cartes d'une fonction, dans l'ordre où elles s'ajoutent à l'Aperçu.
    public static func kinds(for feature: Feature) -> [DrawerCardKind] {
        DrawerCardKind.allCases.filter { self.feature(of: $0) == feature }
    }

    public static func defaultCards(for feature: Feature) -> [DrawerSetup.CardEntry] {
        kinds(for: feature).map { DrawerSetup.CardEntry(kind: $0, size: defaultSize(of: $0)) }
    }
}
