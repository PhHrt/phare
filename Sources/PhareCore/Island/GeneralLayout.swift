import Foundation

/// Disposition de la page Général, réglée par l'utilisateur : des colonnes dans un ordre, chacune avec son contenu,
/// sa largeur et sa page. Une colonne absente de la liste est masquée.
public struct GeneralLayout: Codable, Equatable, Sendable {
    public enum Width: String, Codable, CaseIterable, Sendable {
        case narrow, normal, wide

        public var label: String {
            switch self {
            case .narrow: String(localized: "Étroite")
            case .normal: String(localized: "Normale")
            case .wide: String(localized: "Large")
            }
        }
    }

    /// Ce qu'une colonne peut montrer (selon son genre).
    public enum Content: String, Codable, CaseIterable, Sendable {
        case meeting, flight, cpu, memory, network, quota

        public var label: String {
            switch self {
            case .meeting: String(localized: "Réunion")
            case .flight: String(localized: "Vol")
            case .cpu: String(localized: "Processeur")
            case .memory: String(localized: "Mémoire")
            case .network: String(localized: "Réseau")
            case .quota: String(localized: "Quota Claude")
            }
        }

        /// La fonction dont dépend ce contenu (le quota relève des agents, pas des mesures du Mac).
        public var feature: Feature {
            switch self {
            case .meeting, .flight: .agenda
            case .cpu, .memory, .network: .macStats
            case .quota: .agents
            }
        }
    }

    public struct Column: Codable, Equatable, Identifiable, Sendable {
        public var kind: GeneralColumn
        public var width: Width
        /// 0 : première page, 1 : deuxième.
        public var page: Int
        public var contents: Set<Content>

        public var id: String { kind.rawValue }

        public init(kind: GeneralColumn, width: Width? = nil, page: Int = 0, contents: Set<Content>? = nil) {
            self.kind = kind
            self.width = width ?? (kind == .music ? .wide : .normal)
            self.page = page
            self.contents = contents ?? Set(GeneralLayout.availableContents(kind))
        }

        /// Largeur en points.
        public var points: Double {
            switch width {
            // Mac n'a plus qu'une rangée de petites jauges rondes : il lui faut moins de place.
            // Musique plus compacte (3 décembre 2026) : l'île garde une taille raisonnable.
            // Mac : jauges en colonne, légende à côté.
            case .narrow: kind == .music ? 190 : kind == .mac ? 72 : 130
            case .normal: kind == .music ? 220 : kind == .mac ? 84 : 165
            case .wide: kind == .music ? 250 : kind == .mac ? 110 : 230
            }
        }

        public func shows(_ c: Content) -> Bool { contents.contains(c) }
    }

    public var columns: [Column]

    public init(columns: [Column]) {
        self.columns = columns
    }

    /// Ce qu'on peut choisir d'afficher dans une colonne (vide : rien à choisir).
    public static func availableContents(_ kind: GeneralColumn) -> [Content] {
        switch kind {
        case .today: [.meeting, .flight]
        case .mac: [.cpu, .memory, .network, .quota]
        default: []
        }
    }

    /// Disposition par défaut : l'essentiel en page 1, le reste en page 2.
    public static let standard = GeneralLayout(columns: [
        Column(kind: .music), Column(kind: .today), Column(kind: .reminders),
        Column(kind: .sessions, page: 1), Column(kind: .mac, page: 1), Column(kind: .shortcuts, page: 1),
    ])

    /// Reprend l'ancien réglage (ordre des blocs et blocs cochés) : mêmes colonnes, dans le même ordre ;
    /// les quatre premières en page 1.
    public static func migrated(order: [ExpandedSection], isEnabled: (ExpandedSection) -> Bool) -> GeneralLayout {
        let kinds = IslandPages.columns(order: order, isVisible: isEnabled)
        var columns: [Column] = []
        for (i, kind) in kinds.enumerated() {
            var contents = Set(availableContents(kind))
            if kind == .today {
                if !isEnabled(.agenda) { contents.remove(.meeting) }
                if !isEnabled(.flight) { contents.remove(.flight) }
            }
            if kind == .mac {
                if !isEnabled(.systemStats) { contents.subtract([.cpu, .memory, .network]) }
                if !isEnabled(.claudeUsage) { contents.remove(.quota) }
            }
            columns.append(Column(kind: kind, page: i < 4 ? 0 : 1, contents: contents))
        }
        return GeneralLayout(columns: columns)
    }

    /// Colonnes masquées, qu'on peut ajouter.
    public var hidden: [GeneralColumn] {
        GeneralColumn.allCases.filter { kind in !columns.contains { $0.kind == kind } }
    }

    /// Les colonnes que porte une fonction dans l'île (la météo vit dans la barre du haut, sans colonne).
    public static func columns(for feature: Feature) -> [GeneralColumn] {
        switch feature {
        case .music: [.music]
        case .agenda: [.today, .reminders]
        case .agents: [.sessions]
        case .macStats: [.mac]
        case .shortcuts: [.shortcuts]
        case .shelf: [.shelf]
        case .clipboard: [.clipboard]
        case .weather: []
        }
    }

    /// Quand une fonction arrive dans l'île, ses colonnes absentes s'ajoutent à la fin de la dernière page.
    /// Une colonne déjà présente ne bouge pas ; rien n'est jamais retiré.
    public mutating func addColumns(for feature: Feature) {
        for kind in Self.columns(for: feature) where !columns.contains(where: { $0.kind == kind }) {
            add(kind, page: columns.map(\.page).max() ?? 0)
        }
    }

    /// Pages dans l'ordre (les pages vides sont sautées), chacune avec ses colonnes dans l'ordre choisi.
    /// Avec `available` : quand des colonnes de la première page n'ont rien à montrer, celles de la page suivante
    /// remontent dans la place libre, dans leur ordre, tant qu'elles tiennent.
    public func pages(
        where include: (Column) -> Bool = { _ in true }, available: Double? = nil,
        spacing: Double = IslandPages.columnSpacing
    ) -> [[Column]] {
        let pageNumbers = Set(columns.map(\.page)).sorted()
        var pages = pageNumbers.map { n in columns.filter { $0.page == n && include($0) } }.filter { !$0.isEmpty }
        guard let available, pages.count >= 2 else { return pages }
        var used = pages[0].reduce(0) { $0 + $1.points } + spacing * Double(max(pages[0].count - 1, 0))
        var rest: [Column] = []
        for column in pages[1] {
            let needed = (pages[0].isEmpty ? 0 : spacing) + column.points
            if rest.isEmpty, used + needed <= available {
                pages[0].append(column)
                used += needed
            } else {
                rest.append(column)
            }
        }
        pages[1] = rest
        return pages.filter { !$0.isEmpty }
    }

    // MARK: Colonnes empilées

    /// Une place sur la page : une colonne, ou deux colonnes peu remplies l'une sous l'autre.
    public struct Slot: Equatable, Identifiable, Sendable {
        public var columns: [Column]
        public var id: String { columns.map(\.id).joined(separator: "+") }
        /// Largeur : celle de la plus large des deux.
        public var points: Double { columns.map(\.points).max() ?? 0 }
        public var isStacked: Bool { columns.count > 1 }

        public init(_ columns: [Column]) { self.columns = columns }
    }

    /// Écart vertical entre deux colonnes empilées.
    public static let stackGap: Double = 12
    /// Une pile peut dépasser un peu la colonne la plus haute de la page, jamais plus que ceci.
    public static let stackMinLimit: Double = 120

    /// Pages en places, avec empilement automatique (choix de Paul, 3 décembre 2026) : le but est une île
    /// aussi petite que possible, sans jamais couper le contenu en resserrant les colonnes.
    /// 1. Une page se range ainsi : colonnes côte à côte, puis les deux plus légères (jamais la musique)
    ///    s'empilent tant que la pile reste assez basse (la colonne la plus haute de la page, ou 120 points).
    /// 2. Si la page dépasse quand même la largeur de l'île, sa dernière colonne passe à la page suivante
    ///    (et ainsi de suite) ; une page garde toujours au moins une colonne.
    /// 3. La page 1 accueille ensuite, dans l'ordre, les colonnes suivantes tant qu'elle tient encore
    ///    (empilées ou à côté, selon ce que le rangement trouve de plus étroit).
    /// - Parameters:
    ///   - height: hauteur de chaque colonne (titre compris), en points.
    public func slots(
        where include: (Column) -> Bool = { _ in true }, available: Double,
        spacing: Double = IslandPages.columnSpacing, height: (Column) -> Double
    ) -> [[Slot]] {
        let pageNumbers = Set(columns.map(\.page)).sorted()
        var pages = pageNumbers.map { n in columns.filter { $0.page == n && include($0) } }.filter { !$0.isEmpty }
        guard !pages.isEmpty else { return [] }

        func pack(_ cols: [Column]) -> [Slot] {
            Self.pack(cols, spacing: spacing, height: height)
        }
        func fits(_ cols: [Column]) -> Bool {
            Self.width(of: pack(cols), spacing: spacing) <= available
        }

        // 2. Débordement : la dernière colonne passe à la page suivante.
        var p = 0
        while p < pages.count {
            while pages[p].count > 1, !fits(pages[p]) {
                let moved = pages[p].removeLast()
                if p + 1 < pages.count { pages[p + 1].insert(moved, at: 0) } else { pages.append([moved]) }
            }
            p += 1
        }
        // 3. La page 1 reprend, dans l'ordre, ce qui tient encore.
        if pages.count > 1 {
            while let next = pages[1].first, fits(pages[0] + [next]) {
                pages[0].append(next)
                pages[1].removeFirst()
            }
        }
        return pages.filter { !$0.isEmpty }.map(pack)
    }

    /// Range des colonnes en places : côte à côte, puis empile les deux plus légères tant que la pile reste
    /// assez basse. Jamais la musique dans une pile, jamais plus de deux colonnes par pile.
    static func pack(_ cols: [Column], spacing: Double = IslandPages.columnSpacing, height: (Column) -> Double)
        -> [Slot]
    {
        var slots = cols.map { Slot([$0]) }
        func slotHeight(_ s: Slot) -> Double {
            s.columns.reduce(0) { $0 + height($1) } + stackGap * Double(max(s.columns.count - 1, 0))
        }
        // La plus haute colonne seule de la page fixe la hauteur qu'une pile peut atteindre.
        let cap = max(stackMinLimit, cols.map(height).max() ?? 0)
        while true {
            var best: (i: Int, j: Int, h: Double)?
            for i in slots.indices where !slots[i].isStacked && slots[i].columns[0].kind != .music {
                for j in slots.indices where j > i && !slots[j].isStacked && slots[j].columns[0].kind != .music {
                    let h = slotHeight(slots[i]) + slotHeight(slots[j]) + stackGap
                    if h <= cap, h < (best?.h ?? .infinity) { best = (i, j, h) }
                }
            }
            guard let best else { return slots }
            slots[best.i].columns += slots[best.j].columns
            slots.remove(at: best.j)
        }
    }

    /// Largeur d'une rangée de places, écarts compris.
    static func width(of slots: [Slot], spacing: Double = IslandPages.columnSpacing) -> Double {
        slots.reduce(0) { $0 + $1.points } + spacing * Double(max(slots.count - 1, 0))
    }

    // MARK: Édition

    public mutating func hide(_ kind: GeneralColumn) {
        columns.removeAll { $0.kind == kind }
    }

    public mutating func add(_ kind: GeneralColumn, page: Int) {
        guard !columns.contains(where: { $0.kind == kind }) else { return }
        columns.append(Column(kind: kind, page: page))
    }

    /// Place `kind` juste avant `target` (même page que lui) ; target nil : à la fin de la page `page`.
    public mutating func move(_ kind: GeneralColumn, before target: GeneralColumn?, page: Int) {
        guard let from = columns.firstIndex(where: { $0.kind == kind }) else { return }
        var column = columns.remove(at: from)
        column.page = page
        if let target, let to = columns.firstIndex(where: { $0.kind == target }) {
            columns.insert(column, at: to)
        } else if let last = columns.lastIndex(where: { $0.page == page }) {
            columns.insert(column, at: last + 1)
        } else {
            columns.append(column)
        }
    }

    public mutating func update(_ kind: GeneralColumn, _ change: (inout Column) -> Void) {
        guard let i = columns.firstIndex(where: { $0.kind == kind }) else { return }
        change(&columns[i])
    }

    // MARK: Enregistrement

    public var serialized: String {
        (try? String(data: JSONEncoder().encode(self), encoding: .utf8)) ?? ""
    }

    public init?(serialized: String) {
        guard let data = serialized.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(GeneralLayout.self, from: data)
        else { return nil }
        self = decoded
    }
}

/// Hauteurs des colonnes Étagère et Presse-papiers de l'île (titre compris), même contenu que les cartes du tiroir
/// en plus serré.
public enum FilesColumnSizing {
    public static let title: CGFloat = 21
    /// Vignette de l'étagère (sans nom), trois au plus en rangée.
    public static let thumbnail: CGFloat = 38
    public static let thumbnailSpacing: CGFloat = 5
    public static let visibleFiles = 3
    public static let clipboardRow: CGFloat = 20
    public static let clipboardSpacing: CGFloat = 2
    public static let visibleCopies = 3

    public static func shelf(files: Int) -> CGFloat { title + (files > 0 ? thumbnail : 0) }

    public static func clipboard(items: Int) -> CGFloat {
        let n = min(max(items, 0), visibleCopies)
        return title + CGFloat(n) * clipboardRow + CGFloat(max(n - 1, 0)) * clipboardSpacing
    }
}
