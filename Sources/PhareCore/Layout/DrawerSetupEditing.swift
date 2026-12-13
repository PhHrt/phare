import Foundation

/// Modifications de l'Aperçu et des pages du tiroir, partagées par le mode édition du tiroir et par les réglages
/// (les deux écrivent le même `DrawerSetup`).
extension DrawerSetup {
    /// Retire une carte de l'Aperçu ; la fonction, elle, ne bouge pas.
    public mutating func removeCard(_ kind: DrawerCardKind) {
        overviewCards.removeAll { $0.kind == kind }
    }

    /// Ajoute une carte à la fin de l'Aperçu, à sa taille d'origine. Faux si elle y est déjà.
    @discardableResult
    public mutating func addCard(_ kind: DrawerCardKind) -> Bool {
        guard !overviewCards.contains(where: { $0.kind == kind }) else { return false }
        overviewCards.append(CardEntry(kind: kind))
        return true
    }

    /// Place `kind` juste avant `target` ; `target` nil : à la fin. Sans effet si l'une des deux manque.
    public mutating func moveCard(_ kind: DrawerCardKind, before target: DrawerCardKind?) {
        guard kind != target, let from = overviewCards.firstIndex(where: { $0.kind == kind }) else { return }
        let entry = overviewCards.remove(at: from)
        if let target, let to = overviewCards.firstIndex(where: { $0.kind == target }) {
            overviewCards.insert(entry, at: to)
        } else {
            overviewCards.append(entry)
        }
    }

    /// Une carte qui accepte deux tailles passe de l'une à l'autre ; les autres ne changent pas.
    public mutating func toggleSize(of kind: DrawerCardKind) {
        let sizes = CardCatalog.allowedSizes(of: kind)
        guard sizes.count > 1, let i = overviewCards.firstIndex(where: { $0.kind == kind }) else { return }
        let current = sizes.firstIndex(of: overviewCards[i].size) ?? 0
        overviewCards[i].size = sizes[(current + 1) % sizes.count]
    }

    public mutating func setPage(_ id: DrawerPageID, enabled: Bool) {
        guard let i = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[i].enabled = enabled
    }

    /// Place la page `id` juste avant `target` ; `target` nil : à la fin.
    public mutating func movePage(_ id: DrawerPageID, before target: DrawerPageID?) {
        guard id != target, let from = pages.firstIndex(where: { $0.id == id }) else { return }
        let entry = pages.remove(at: from)
        if let target, let to = pages.firstIndex(where: { $0.id == target }) {
            pages.insert(entry, at: to)
        } else {
            pages.append(entry)
        }
    }

    /// Aucune page activée : le tiroir ne s'ouvre pas.
    public var hasNoPage: Bool { enabledPages.isEmpty }
}

/// Pile d'annulation d'une séance d'édition : on y pose l'état d'avant chaque modification, « annuler » rend le
/// dernier. En mémoire seulement, vidée à la fin de la séance.
public struct EditHistory<State: Equatable & Sendable>: Sendable {
    public static var limit: Int { 50 }
    public private(set) var states: [State] = []

    public init() {}

    public var canUndo: Bool { !states.isEmpty }

    /// Garde l'état d'avant une modification (rien si la modification n'a rien changé).
    public mutating func record(before: State, after: State) {
        guard before != after else { return }
        states.append(before)
        if states.count > Self.limit { states.removeFirst(states.count - Self.limit) }
    }

    /// L'état à rétablir, ou nil s'il n'y a rien à annuler.
    public mutating func undo() -> State? { states.popLast() }

    public mutating func clear() { states.removeAll() }
}

/// Le choix fait pour une fonction dans les réglages : où elle vit, ou masquée (son interrupteur éteint).
public enum FeatureChoice: CaseIterable, Sendable {
    case island, drawer, hidden

    public var label: String {
        switch self {
        case .island: Placement.island.label
        case .drawer: Placement.drawer.label
        case .hidden: String(localized: "Masqué")
        }
    }

    /// L'endroit choisi ; nil pour « masqué ».
    public var placement: Placement? {
        switch self {
        case .island: .island
        case .drawer: .drawer
        case .hidden: nil
        }
    }

    /// Les choix permis pour cette fonction (masquer l'est toujours).
    public static func allowed(for feature: Feature) -> [FeatureChoice] {
        allCases.filter { $0.placement.map(feature.allowedPlacements.contains) ?? true }
    }

    public static func current(placement: Placement, enabled: Bool) -> FeatureChoice {
        guard enabled else { return .hidden }
        return placement == .island ? .island : .drawer
    }
}
