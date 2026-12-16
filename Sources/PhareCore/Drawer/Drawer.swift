import CoreGraphics
import Foundation

/// Côté de l'écran d'où sort le tiroir.
public enum DrawerSide: String, CaseIterable, Sendable {
    case right, left
}

/// Les trois pages d'origine du tiroir. Une édition peut en ajouter d'autres (`DrawerPageID` est ouvert).
public enum DrawerPage: String, CaseIterable, Sendable {
    case overview, agents, library

    public var title: String {
        switch self {
        case .overview: String(localized: "Aperçu")
        case .agents: String(localized: "Agents")
        case .library: String(localized: "Bibliothèque")
        }
    }
}

/// Géométrie du tiroir.
public enum DrawerGeometry {
    public static let width: CGFloat = 300
    public static let inset: CGFloat = 12
    public static let cornerRadius: CGFloat = 22

    /// Cadre du tiroir ouvert : 12 pt du bord, 12 pt sous la barre des menus et au-dessus du Dock
    /// (`visibleFrame` exclut déjà les deux).
    public static func frame(visibleFrame: CGRect, side: DrawerSide) -> CGRect {
        let x = side == .right ? visibleFrame.maxX - inset - width : visibleFrame.minX + inset
        return CGRect(
            x: x, y: visibleFrame.minY + inset, width: width,
            height: max(0, visibleFrame.height - 2 * inset))
    }

    /// Cadre d'un tiroir de `height` pt de haut, centré à la hauteur `centerY` et gardé dans le cadre maximal
    /// (12 pt sous la barre des menus et au-dessus du Dock). Une hauteur trop grande est ramenée au maximum.
    public static func frame(visibleFrame: CGRect, side: DrawerSide, height: CGFloat, centerY: CGFloat) -> CGRect {
        let limit = frame(visibleFrame: visibleFrame, side: side)
        let h = min(max(height, 0), limit.height)
        let y = min(max(centerY - h / 2, limit.minY), limit.maxY - h)
        return CGRect(x: limit.minX, y: y, width: width, height: h)
    }

    /// Zone où le pointeur reste « dans » le tiroir : son cadre, prolongé jusqu'au bord de l'écran
    /// (le pointeur y arrive, collé au bord, à 12 pt du tiroir).
    public static func hitRect(frame: CGRect, screen: CGRect, side: DrawerSide) -> CGRect {
        switch side {
        case .right: CGRect(x: frame.minX, y: frame.minY, width: screen.maxX - frame.minX + 1, height: frame.height)
        case .left: CGRect(x: screen.minX - 1, y: frame.minY, width: frame.maxX - screen.minX + 1, height: frame.height)
        }
    }
}

/// Détecte un pointeur resté collé au bord de l'écran, sur toute sa hauteur sauf les coins : machine à états à injecter
/// avec la position, l'écran, le côté et l'heure. Une fois `.open` rendu, elle se tait jusqu'à ce que le
/// pointeur quitte la zone.
public struct EdgeDwell: Equatable, Sendable {
    public enum Event: Equatable, Sendable { case open }

    public static let edgeDistance: CGFloat = 2
    /// Les 40 pt du haut (barre des menus) et du bas (coin actif, Note rapide par défaut) n'ouvrent rien.
    public static let topExclusion: CGFloat = 40
    public static let bottomExclusion: CGFloat = 40
    public static let delay: TimeInterval = 0.4

    public private(set) var since: TimeInterval?
    private var fired = false

    public init() {}

    /// Vrai si une minuterie doit encore tourner (dans la zone, pas encore ouvert).
    public var isTiming: Bool { since != nil && !fired }

    public mutating func reset() {
        since = nil
        fired = false
    }

    public static func inZone(pointer: CGPoint, screen: CGRect, side: DrawerSide) -> Bool {
        guard !screen.isEmpty else { return false }
        let nearEdge: Bool =
            switch side {
            case .right: pointer.x >= screen.maxX - edgeDistance && pointer.x <= screen.maxX + 1
            case .left: pointer.x <= screen.minX + edgeDistance && pointer.x >= screen.minX - 1
            }
        guard nearEdge else { return false }
        return pointer.y >= screen.minY + bottomExclusion && pointer.y <= screen.maxY - topExclusion
    }

    public mutating func feed(pointer: CGPoint, screen: CGRect, side: DrawerSide, now: TimeInterval) -> Event? {
        guard Self.inZone(pointer: pointer, screen: screen, side: side) else {
            reset()
            return nil
        }
        let start = since ?? now
        since = start
        guard !fired, now - start >= Self.delay else { return nil }
        fired = true
        return .open
    }
}

/// Taille d'une carte : une des deux colonnes, ou les deux.
public enum DrawerCardSize: String, Codable, Sendable { case small, wide }

public struct DrawerCardSpec: Equatable, Sendable {
    public var id: Int
    public var size: DrawerCardSize
    public var height: CGFloat
    public init(id: Int, size: DrawerCardSize, height: CGFloat) {
        self.id = id
        self.size = size
        self.height = height
    }
}

/// Une rangée de la grille : une carte large, ou une ou deux petites.
public struct DrawerRow: Equatable, Sendable {
    public var cards: [DrawerCardSpec]
    public var height: CGFloat { cards.map(\.height).max() ?? 0 }
}

/// Répartition des cartes en pages, sur une grille de deux colonnes.
public enum DrawerLayout {
    public static let spacing: CGFloat = 9

    /// Rangées dans l'ordre : les petites cartes se rangent deux par deux, une carte large prend sa rangée
    /// (une petite seule avant une large garde sa rangée : l'ordre ne change jamais).
    public static func rows(of cards: [DrawerCardSpec]) -> [DrawerRow] {
        var rows: [DrawerRow] = []
        var pending: DrawerCardSpec?
        for card in cards {
            switch card.size {
            case .wide:
                if let p = pending {
                    rows.append(DrawerRow(cards: [p]))
                    pending = nil
                }
                rows.append(DrawerRow(cards: [card]))
            case .small:
                if let p = pending {
                    rows.append(DrawerRow(cards: [p, card]))
                    pending = nil
                } else {
                    pending = card
                }
            }
        }
        if let p = pending { rows.append(DrawerRow(cards: [p])) }
        return rows
    }

    public static func height(of rows: [DrawerRow]) -> CGFloat {
        rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
    }

    /// Pages de rangées pour une hauteur disponible. Une rangée qui ne tient pas passe à la page suivante ;
    /// chaque page garde au moins une carte (une rangée de deux cartes trop hautes est coupée en deux).
    public static func pack(_ cards: [DrawerCardSpec], availableHeight: CGFloat) -> [[DrawerRow]] {
        var queue = rows(of: cards)
        var pages: [[DrawerRow]] = []
        var page: [DrawerRow] = []
        var used: CGFloat = 0
        var i = 0
        while i < queue.count {
            let row = queue[i]
            let needed = used + (page.isEmpty ? 0 : spacing) + row.height
            if page.isEmpty || needed <= availableHeight {
                if page.isEmpty, row.height > availableHeight, row.cards.count == 2 {
                    queue.replaceSubrange(i...i, with: row.cards.map { DrawerRow(cards: [$0]) })
                    continue
                }
                page.append(row)
                used = needed
                i += 1
            } else {
                pages.append(page)
                page = []
                used = 0
            }
        }
        if !page.isEmpty { pages.append(page) }
        return pages
    }
}

/// Une section de contenu du tiroir (Aperçu, Agents, Bibliothèque) : la hauteur qu'elle veut, et celle en dessous
/// de laquelle elle ne descend pas (la Bibliothèque défile : son minimum est bien plus petit que sa hauteur voulue).
public struct DrawerSection: Equatable, Sendable {
    public var page: DrawerPageID
    public var height: CGFloat
    public var minHeight: CGFloat
    /// Une section exclusive a son écran à elle : elle ne se réunit jamais avec une autre (pages ajoutées par une édition).
    public var exclusive: Bool
    public init(page: DrawerPageID, height: CGFloat, minHeight: CGFloat? = nil, exclusive: Bool = false) {
        self.page = page
        self.height = height
        self.minHeight = minHeight ?? height
        self.exclusive = exclusive
    }
}

/// Regroupement des sections en pages : le moins de pages possible, dans l'ordre.
public enum DrawerPages {
    /// Hauteur minimale de la Bibliothèque : la recherche et quelques éléments.
    public static let libraryMinimum: CGFloat = 260

    /// Sections par page. On remplit la page tant que la section suivante, à sa hauteur minimale, tient dans
    /// `available` (avec l'écart entre cartes) ; sinon page suivante. Une section seule garde sa page même si elle
    /// est trop haute (ses cartes se répartissent alors en sous-pages). Chaque section est placée une fois, l'ordre
    /// ne change pas, et il n'y a jamais plus de pages que de sections.
    public static func merge(sections: [DrawerSection], available: CGFloat) -> [[DrawerPageID]] {
        var pages: [[DrawerPageID]] = []
        var page: [DrawerPageID] = []
        var used: CGFloat = 0
        var alone = false
        for section in sections {
            let needed = used + (page.isEmpty ? 0 : DrawerLayout.spacing) + section.minHeight
            if page.isEmpty || (needed <= available && !section.exclusive && !alone) {
                page.append(section.page)
                used = needed
            } else {
                pages.append(page)
                page = [section.page]
                used = section.minHeight
            }
            alone = section.exclusive
        }
        if !page.isEmpty { pages.append(page) }
        return pages
    }

    /// Hauteur maximale du contenu des pages : une constante, la même pour toutes les pages (le tiroir ne saute
    /// jamais d'une page à l'autre, et ne dépend plus du contenu).
    public static let contentCap: CGFloat = 460

    /// Hauteur du contenu commune à toutes les pages : `contentCap`, ou la place de l'écran si elle est plus petite.
    /// Toutes les pages, y compris les « élastiques » (Aperçu qui coupe ses cartes, Calendrier qui répartit sa frise et
    /// sa liste), sont calculées avec cette hauteur comme place disponible. Chaque page reste ancrée en haut.
    public static func contentHeight(available: CGFloat) -> CGFloat {
        min(contentCap, max(available, 0))
    }

    /// Hauteur de la Bibliothèque dans `room` pt : celle de son contenu, au moins `libraryMinimum`, jamais plus que la place.
    public static func libraryHeight(content: CGFloat, room: CGFloat) -> CGFloat {
        max(1, min(max(content, libraryMinimum), room))
    }
}

/// Tiroir ouvert par un dépôt de fichier : il reste ouvert tant que le pointeur ne l'a pas visité, au moins
/// `minimum` secondes ; dès que le pointeur y est entré puis en est sorti, il peut se refermer. Machine à états
/// à injecter avec la position (dans le tiroir ou non) et l'heure.
public struct DropHold: Equatable, Sendable {
    public static let minimum: TimeInterval = 3

    public private(set) var openedAt: TimeInterval
    public private(set) var entered = false

    public init(openedAt: TimeInterval) {
        self.openedAt = openedAt
    }

    /// Vrai quand le tiroir doit se refermer : le pointeur est entré puis sorti, ou le délai est écoulé sans
    /// que le pointeur soit jamais entré.
    public mutating func shouldClose(pointerInside: Bool, now: TimeInterval) -> Bool {
        if pointerInside {
            entered = true
            return false
        }
        return entered || now - openedAt >= Self.minimum
    }
}

/// Balayage à deux doigts dans le tiroir : doigts vers la gauche = page suivante, vers la droite = page
/// précédente (comme sur iPhone). Pas de tour complet : au bout, rien ne bouge.
public enum DrawerPaging {
    /// Page à montrer après le geste, ou nil si le geste ne change rien (vertical, ou déjà au bout).
    public static func target(current: Int, count: Int, swipe: IslandSwipe.Direction) -> Int? {
        let step: Int
        switch swipe {
        case .left: step = 1
        case .right: step = -1
        case .up, .down: return nil
        }
        let next = current + step
        return (0..<count).contains(next) ? next : nil
    }
}

/// Petits textes du tiroir qui s'accordent.
public enum DrawerText {
    /// « + 1 autre », « + 2 autres » : ce qui est replié sous une liste.
    public static func more(_ count: Int) -> String {
        count == 1 ? String(localized: "+ 1 autre") : String(localized: "+ \(count) autres")
    }
}
