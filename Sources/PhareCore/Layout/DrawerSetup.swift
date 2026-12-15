import Foundation

/// Identifiant d'une page du tiroir. Une chaîne plutôt qu'une énumération : une autre édition peut ajouter ses
/// pages sans casser un réglage enregistré.
public struct DrawerPageID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let overview = DrawerPageID(rawValue: "overview")
    public static let agents = DrawerPageID(rawValue: "agents")
    public static let library = DrawerPageID(rawValue: "library")

    /// Les pages que cette version connaît, dans l'ordre d'origine.
    public static let known: [DrawerPageID] = [.overview, .agents, .library]
}

extension DrawerPage {
    public var id: DrawerPageID { DrawerPageID(rawValue: rawValue) }
    public init?(id: DrawerPageID) { self.init(rawValue: id.rawValue) }
}

/// Mise en place du tiroir et de l'île choisie par l'utilisateur : où vit chaque fonction, quelles pages du
/// tiroir existent, et quelles cartes l'Aperçu montre, dans quel ordre et à quelle taille.
/// Le placement ne connaît que Île et Tiroir : « masqué » est l'interrupteur de la fonction (préférences).
/// Une fonction masquée ou déplacée garde son rang dans l'Aperçu pour quand elle revient.
public struct DrawerSetup: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public struct PageEntry: Codable, Equatable, Sendable {
        public var id: DrawerPageID
        public var enabled: Bool
        public init(id: DrawerPageID, enabled: Bool = true) {
            self.id = id
            self.enabled = enabled
        }
    }

    public struct CardEntry: Codable, Equatable, Sendable {
        public var kind: DrawerCardKind
        public var size: DrawerCardSize
        public init(kind: DrawerCardKind, size: DrawerCardSize? = nil) {
            self.kind = kind
            self.size = size ?? CardCatalog.defaultSize(of: kind)
        }

        // Une taille inconnue ou interdite ramène la carte à sa taille d'origine plutôt que de la perdre.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let kind = try c.decode(DrawerCardKind.self, forKey: .kind)
            let size = try? c.decode(DrawerCardSize.self, forKey: .size)
            self.init(kind: kind, size: size)
        }

        private enum CodingKeys: String, CodingKey { case kind, size }
    }

    public var version = DrawerSetup.currentVersion
    public var placements: [Feature: Placement]
    public var pages: [PageEntry]
    public var overviewCards: [CardEntry]

    public init(
        placements: [Feature: Placement] = Dictionary(
            uniqueKeysWithValues: Feature.allCases.map { ($0, $0.defaultPlacement) }),
        pages: [PageEntry] = DrawerPageID.known.map { PageEntry(id: $0) },
        overviewCards: [CardEntry] = DrawerSetup.defaultOverview
    ) {
        self.placements = placements
        self.pages = pages
        self.overviewCards = overviewCards
    }

    /// L'Aperçu d'origine : les mesures du Mac. L'étagère et le presse-papiers vivent dans la Bibliothèque ; leur
    /// carte s'ajoute à la main, et la section quitte alors la Bibliothèque (une fonction, un seul endroit).
    public static let defaultOverview: [CardEntry] =
        [.cpu, .memory, .battery, .network].map { CardEntry(kind: $0) }

    public static let standard = DrawerSetup()

    /// Le réglage d'origine d'une édition qui ajoute ses pages (`extraPages`) : l'Aperçu reste en tête (le tiroir
    /// s'ouvre sur la première page), puis les pages de l'édition, puis le reste de Phare.
    public static func standard(extraPages: [DrawerPageID]) -> DrawerSetup {
        let extras = extraPages.filter { !DrawerPageID.known.contains($0) }
        let rest = DrawerPageID.known.filter { $0 != .overview }
        let pages = ([.overview] + extras + rest).map { PageEntry(id: $0) }
        return DrawerSetup(pages: pages).validated(extraPages: extraPages)
    }

    // MARK: Placements

    /// Où vit la fonction : le choix enregistré s'il est permis, sinon le défaut.
    public func placement(of feature: Feature) -> Placement {
        if let p = placements[feature], feature.allowedPlacements.contains(p) { return p }
        return feature.defaultPlacement
    }

    /// Change l'endroit d'une fonction ; un placement non permis est refusé (faux). Quand elle arrive dans le
    /// tiroir, ses cartes absentes de l'Aperçu s'ajoutent à la fin.
    @discardableResult
    public mutating func setPlacement(_ placement: Placement, for feature: Feature) -> Bool {
        guard feature.allowedPlacements.contains(placement) else { return false }
        placements[feature] = placement
        // Les fonctions de la Bibliothèque y retrouvent leur section, sans carte ajoutée d'office.
        if placement == .drawer, !Self.libraryFeatures.contains(feature) {
            for card in CardCatalog.defaultCards(for: feature)
            where !overviewCards.contains(where: { $0.kind == card.kind }) {
                overviewCards.append(card)
            }
        }
        return true
    }

    // MARK: Cartes

    /// Les cartes de l'Aperçu à montrer, dans l'ordre choisi : celles dont la fonction est dans le tiroir et activée.
    public func visibleOverviewCards(isEnabled: (Feature) -> Bool) -> [CardEntry] {
        overviewCards.filter { shows($0.kind, isEnabled: isEnabled) }
    }

    /// Les cartes qu'on peut encore ajouter à l'Aperçu (fonction dans le tiroir et activée, carte absente).
    public func availableCardsToAdd(isEnabled: (Feature) -> Bool) -> [DrawerCardKind] {
        DrawerCardKind.allCases.filter { kind in
            shows(kind, isEnabled: isEnabled) && !overviewCards.contains { $0.kind == kind }
        }
    }

    private func shows(_ kind: DrawerCardKind, isEnabled: (Feature) -> Bool) -> Bool {
        let feature = CardCatalog.feature(of: kind)
        return placement(of: feature) == .drawer && isEnabled(feature)
    }

    // MARK: Bibliothèque

    /// Fonctions qui ont une section dans la Bibliothèque.
    public static let libraryFeatures: Set<Feature> = [.shelf, .clipboard]

    /// La section de la Bibliothèque se montre : fonction dans le tiroir et activée, et pas déjà en carte dans
    /// l'Aperçu (la carte la remplace).
    public func libraryShows(_ feature: Feature, isEnabled: (Feature) -> Bool) -> Bool {
        guard Self.libraryFeatures.contains(feature), placement(of: feature) == .drawer, isEnabled(feature) else {
            return false
        }
        return !overviewCards.contains { CardCatalog.feature(of: $0.kind) == feature }
    }

    // MARK: Pages

    /// Pages activées, dans l'ordre choisi.
    public var enabledPages: [DrawerPageID] { pages.filter(\.enabled).map(\.id) }

    /// Pages qui ont de quoi s'afficher : activées, et avec une fonction dans le tiroir et activée (l'Aperçu :
    /// au moins une carte à dessiner, `drawsCard` dit lesquelles le sont). Une page ajoutée par une édition
    /// s'affiche si `isExtraAvailable` le dit. Sans aucune page, le tiroir ne s'ouvre pas.
    public func availablePages(
        isEnabled: (Feature) -> Bool, drawsCard: (DrawerCardKind) -> Bool = { _ in true },
        isExtraAvailable: (DrawerPageID) -> Bool = { _ in false }
    ) -> [DrawerPageID] {
        func inDrawer(_ f: Feature) -> Bool { placement(of: f) == .drawer && isEnabled(f) }
        return enabledPages.filter { id in
            switch id {
            case .overview: visibleOverviewCards(isEnabled: isEnabled).contains { drawsCard($0.kind) }
            case .agents: inDrawer(.agents)
            case .library: Self.libraryFeatures.contains { libraryShows($0, isEnabled: isEnabled) }
            default: isExtraAvailable(id)
            }
        }
    }

    // MARK: Validation

    /// Version propre du réglage : pages inconnues ou en double retirées, pages connues manquantes remises à
    /// la fin, cartes en double retirées, tailles interdites ramenées à la taille d'origine, placements interdits retirés.
    /// `extraPages` : les pages qu'une édition ajoute ; elles sont connues, et celles qui manquent reviennent en tête.
    public func validated(extraPages: [DrawerPageID] = []) -> DrawerSetup {
        var result = self
        result.version = Self.currentVersion
        result.placements = placements.filter { $0.key.allowedPlacements.contains($0.value) }
        var seenPages = Set<DrawerPageID>()
        let known = DrawerPageID.known + extraPages.filter { !DrawerPageID.known.contains($0) }
        result.pages = pages.filter { known.contains($0.id) && seenPages.insert($0.id).inserted }
        let missingExtras = extraPages.filter { !seenPages.contains($0) && !DrawerPageID.known.contains($0) }
        result.pages.insert(contentsOf: missingExtras.map { PageEntry(id: $0) }, at: 0)
        for id in DrawerPageID.known where !seenPages.contains(id) { result.pages.append(PageEntry(id: id)) }
        var seenCards = Set<DrawerCardKind>()
        result.overviewCards = overviewCards.filter { seenCards.insert($0.kind).inserted }.map { card in
            CardCatalog.allowedSizes(of: card.kind).contains(card.size)
                ? card : CardEntry(kind: card.kind)
        }
        return result
    }

    // MARK: Enregistrement

    // Dictionnaire de placements enregistré sous forme de texte (clé et valeur) : un placement ou une fonction
    // inconnus d'une autre version sont ignorés, pas fatals.
    private enum CodingKeys: String, CodingKey { case version, placements, pages, overviewCards }

    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self = .standard
        version = (try? c.decode(Int.self, forKey: .version)) ?? Self.currentVersion
        if let raw = try? c.decode([String: String].self, forKey: .placements) {
            var decoded: [Feature: Placement] = [:]
            for (key, value) in raw {
                if let f = Feature(rawValue: key), let p = Placement(rawValue: value) { decoded[f] = p }
            }
            placements = decoded
        }
        if let raw = try? c.decode([Lossy<PageEntry>].self, forKey: .pages) { pages = raw.compactMap(\.value) }
        if let raw = try? c.decode([Lossy<CardEntry>].self, forKey: .overviewCards) {
            overviewCards = raw.compactMap(\.value)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(
            Dictionary(uniqueKeysWithValues: placements.map { ($0.key.rawValue, $0.value.rawValue) }),
            forKey: .placements)
        try c.encode(pages, forKey: .pages)
        try c.encode(overviewCards, forKey: .overviewCards)
    }

    public var serialized: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? String(data: encoder.encode(self), encoding: .utf8)) ?? ""
    }

    /// Lit un réglage enregistré (tolérant), puis le valide.
    public init?(serialized: String, extraPages: [DrawerPageID] = []) {
        guard let data = serialized.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(DrawerSetup.self, from: data)
        else { return nil }
        self = decoded.validated(extraPages: extraPages)
    }
}
