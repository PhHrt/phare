import CoreGraphics
import Foundation

/// Ce que l'Aperçu dessine pour une suite de cartes : chaque carte seule, ou les petites cartes système
/// (Processeur, Mémoire, Batterie, Réseau) réunies en une rangée « Système ». Regroupement à l'affichage seulement :
/// la composition enregistrée ne change pas.
public enum SystemGrouping {
    public enum Item: Equatable, Sendable {
        case card(DrawerCardKind)
        case system([DrawerCardKind])
    }

    /// Les cartes réunies par la rangée, dans leur ordre de catalogue.
    public static let kinds: Set<DrawerCardKind> = [.cpu, .memory, .battery, .network]

    /// Hauteur de la rangée « Système » : libellé, jauges, valeurs et marges.
    public static let rowHeight: CGFloat = 78

    /// Au moins deux cartes système : elles deviennent une seule rangée, à la place de la première, dans l'ordre
    /// choisi. Une seule : elle reste telle quelle. `editing` : rien n'est regroupé (chaque carte reste éditable).
    public static func items(_ cards: [DrawerCardKind], editing: Bool = false) -> [Item] {
        let system = cards.filter(kinds.contains)
        guard !editing, system.count >= 2 else { return cards.map(Item.card) }
        var result: [Item] = []
        var placed = false
        for kind in cards {
            if kinds.contains(kind) {
                if !placed {
                    result.append(.system(system))
                    placed = true
                }
            } else {
                result.append(.card(kind))
            }
        }
        return result
    }
}
