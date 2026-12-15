import CoreGraphics
import Foundation
import Testing

@testable import PhareCore

@Suite("Placement des fonctions et mise en place du tiroir")
struct DrawerSetupTests {
    let allEnabled: (Feature) -> Bool = { _ in true }

    @Test func neutralDefaults() {
        let s = DrawerSetup.standard
        for f in [Feature.music, .agenda, .weather, .agents, .shortcuts] { #expect(s.placement(of: f) == .island) }
        for f in [Feature.macStats, .shelf, .clipboard] { #expect(s.placement(of: f) == .drawer) }
        #expect(s.overviewCards.map(\.kind) == [.cpu, .memory, .battery, .network])
        #expect(s.enabledPages == [.overview, .agents, .library])
        #expect(s == s.validated())
    }

    @Test func refusesDisallowedPlacement() {
        var s = DrawerSetup.standard
        let refused = [Feature.music, .weather, .shortcuts].map { s.setPlacement(.drawer, for: $0) }
        #expect(refused == [false, false, false])
        #expect(s == .standard)
        // Un réglage enregistré avec un placement interdit retombe sur le défaut.
        s.placements[.music] = .drawer
        #expect(s.placement(of: .music) == .island)
        #expect(s.validated().placements[.music] == nil)
    }

    @Test func arrivalInDrawerAppendsDefaultCards() {
        var s = DrawerSetup.standard
        let accepted = [s.setPlacement(.drawer, for: .agenda), s.setPlacement(.drawer, for: .agents)]
        #expect(accepted == [true, true])
        #expect(s.overviewCards.suffix(3).map(\.kind) == [.today, .agents, .quota])
        // Une carte déjà là ne bouge pas et ne se double pas.
        s.setPlacement(.drawer, for: .agents)
        #expect(s.overviewCards.filter { $0.kind == .agents }.count == 1)
    }

    @Test func leavingDrawerHidesWithoutLosingOrder() {
        var s = DrawerSetup.standard
        let before = s.visibleOverviewCards(isEnabled: allEnabled)
        s.setPlacement(.island, for: .macStats)
        #expect(s.visibleOverviewCards(isEnabled: allEnabled).isEmpty)
        s.setPlacement(.drawer, for: .macStats)
        #expect(s.visibleOverviewCards(isEnabled: allEnabled) == before)
    }

    @Test func disabledFeatureHidesItsCards() {
        let s = DrawerSetup.standard
        let cards = s.visibleOverviewCards { $0 != .macStats }
        #expect(cards.isEmpty)
        #expect(s.availableCardsToAdd(isEnabled: allEnabled) == [.shelf, .clipboard])
        var t = s
        t.overviewCards.removeAll { $0.kind == .battery }
        #expect(t.availableCardsToAdd(isEnabled: allEnabled) == [.battery, .shelf, .clipboard])
        #expect(t.availableCardsToAdd { $0 != .macStats } == [.shelf, .clipboard])
    }

    /// Une fonction, un seul endroit, même dans le tiroir : la carte de l'Aperçu remplace la section de la
    /// Bibliothèque, et la Bibliothèque disparaît quand elle n'a plus rien.
    @Test func overviewCardReplacesLibrarySection() {
        var s = DrawerSetup.standard
        #expect(s.libraryShows(.shelf, isEnabled: allEnabled))
        #expect(s.libraryShows(.clipboard, isEnabled: allEnabled))
        #expect(!s.libraryShows(.macStats, isEnabled: allEnabled))
        s.overviewCards.append(.init(kind: .shelf))
        #expect(!s.libraryShows(.shelf, isEnabled: allEnabled))
        #expect(s.availablePages(isEnabled: allEnabled).contains(.library))
        s.overviewCards.append(.init(kind: .clipboard))
        #expect(!s.availablePages(isEnabled: allEnabled).contains(.library))
        // L'étagère arrive dans le tiroir : elle retrouve sa section, sans carte ajoutée d'office.
        var t = DrawerSetup.standard
        t.setPlacement(.island, for: .shelf)
        t.setPlacement(.drawer, for: .shelf)
        #expect(t.overviewCards == DrawerSetup.standard.overviewCards)
        #expect(t.libraryShows(.shelf, isEnabled: allEnabled))
    }

    @Test func pagesAvailability() {
        var s = DrawerSetup.standard
        #expect(s.availablePages(isEnabled: allEnabled) == [.overview, .library])
        s.setPlacement(.drawer, for: .agents)
        #expect(s.availablePages(isEnabled: allEnabled) == [.overview, .agents, .library])
        s.pages[0].enabled = false
        #expect(s.availablePages(isEnabled: allEnabled) == [.agents, .library])
        s.pages[1].enabled = false
        s.pages[2].enabled = false
        #expect(s.availablePages(isEnabled: allEnabled).isEmpty)
        #expect(s.enabledPages.isEmpty)
        // La Bibliothèque a besoin de l'étagère ou du presse-papiers dans le tiroir et activés.
        var lib = DrawerSetup.standard
        #expect(lib.availablePages { $0 != .shelf && $0 != .clipboard && $0 != .macStats } == [])
        lib.setPlacement(.island, for: .shelf)
        #expect(lib.availablePages(isEnabled: allEnabled).contains(.library))
        lib.setPlacement(.island, for: .clipboard)
        #expect(!lib.availablePages(isEnabled: allEnabled).contains(.library))
    }

    @Test func tolerantDecoding() throws {
        let json = """
            {"version": 9, "extra": 1,
             "placements": {"agents": "drawer", "inconnue": "drawer", "shelf": "ailleurs", "music": "drawer"},
             "pages": [{"id": "library", "enabled": false}, {"id": "futur", "enabled": true},
                       {"id": "library", "enabled": true}, {"id": "overview", "enabled": true}],
             "overviewCards": [{"kind": "cpu", "size": "wide"}, {"kind": "hologramme", "size": "small"},
                               {"kind": "cpu", "size": "small"}, {"kind": "quota", "size": "small"},
                               {"kind": "today", "size": "gigantesque"}]}
            """
        let s = try #require(DrawerSetup(serialized: json))
        #expect(s.version == DrawerSetup.currentVersion)
        #expect(s.placement(of: .agents) == .drawer)
        #expect(s.placement(of: .shelf) == .drawer)
        #expect(s.placement(of: .music) == .island)
        // Pages : inconnue et doublon retirés, la page absente remise à la fin.
        #expect(s.pages.map(\.id) == [.library, .overview, .agents])
        #expect(s.pages[0].enabled == false)
        // Cartes : inconnue et doublon retirés, taille interdite ou inconnue ramenée au défaut, quota « small » permis.
        #expect(s.overviewCards.map(\.kind) == [.cpu, .quota, .today])
        #expect(s.overviewCards.map(\.size) == [.small, .small, .wide])
    }

    @Test func extraPagesFollowOverviewAndSurviveValidation() throws {
        let a = DrawerPageID(rawValue: "a"), b = DrawerPageID(rawValue: "b")
        // Réglage d'origine d'une édition : l'Aperçu en tête, puis ses pages dans l'ordre donné, puis le reste.
        let s = DrawerSetup.standard(extraPages: [a, b])
        #expect(s.pages.map(\.id) == [.overview, a, b, .agents, .library])
        // Sans l'édition, ces pages sont inconnues et disparaissent ; avec elle, elles restent où elles sont.
        let json = s.serialized
        #expect(try #require(DrawerSetup(serialized: json)).pages.map(\.id) == [.overview, .agents, .library])
        #expect(try #require(DrawerSetup(serialized: json, extraPages: [a, b])) == s)
        // Une page ajoutée après coup revient en tête, sans toucher au reste.
        var moved = DrawerSetup.standard
        moved.movePage(.library, before: .overview)
        let c = DrawerPageID(rawValue: "c")
        #expect(moved.validated(extraPages: [c]).pages.map(\.id) == [c, .library, .overview, .agents])
    }

    @Test func extraPageAvailabilityIsDecidedByTheEdition() {
        let a = DrawerPageID(rawValue: "a")
        var s = DrawerSetup.standard(extraPages: [a])
        #expect(!s.availablePages(isEnabled: allEnabled).contains(a))
        #expect(s.availablePages(isEnabled: allEnabled, isExtraAvailable: { $0 == a }).contains(a))
        s.setPage(a, enabled: false)
        #expect(!s.availablePages(isEnabled: allEnabled, isExtraAvailable: { _ in true }).contains(a))
    }

    @Test func emptyOrBrokenJSON() {
        #expect(DrawerSetup(serialized: "n'importe quoi") == nil)
        #expect(DrawerSetup(serialized: "{}") == .standard)
    }

    @Test func serializedRoundTrip() throws {
        var s = DrawerSetup.standard
        s.setPlacement(.drawer, for: .agents)
        s.setPlacement(.island, for: .clipboard)
        s.pages[1].enabled = false
        s.overviewCards.swapAt(0, 3)
        let back = try #require(DrawerSetup(serialized: s.serialized))
        #expect(back == s)
        #expect(back.overviewCards.first?.kind == .network)
    }

    @Test func catalogIsCoherent() {
        for kind in DrawerCardKind.allCases {
            #expect(CardCatalog.allowedSizes(of: kind).contains(CardCatalog.defaultSize(of: kind)))
            #expect(CardCatalog.kinds(for: CardCatalog.feature(of: kind)).contains(kind))
            #expect(Feature.agenda.allowedPlacements.contains(.drawer) || CardCatalog.feature(of: kind) != .agenda)
        }
        // Chaque fonction qui a des cartes peut vivre dans le tiroir.
        for f in Feature.allCases where !CardCatalog.kinds(for: f).isEmpty {
            #expect(f.allowedPlacements.contains(.drawer))
        }
        #expect(CardCatalog.defaultCards(for: .macStats).map(\.kind) == [.cpu, .memory, .battery, .network])
    }

    @Test func columnsFollowFeatures() {
        #expect(GeneralColumn.mac.feature == .macStats)
        #expect(GeneralColumn.reminders.feature == .agenda)
        #expect(GeneralColumn.sessions.feature == .agents)
        #expect(GeneralLayout.Content.quota.feature == .agents)
        #expect(GeneralColumn.shelf.title == "Étagère")
        #expect(GeneralColumn.clipboard.width == 150)
        // L'étagère et le presse-papiers ne sont pas dans la disposition d'origine, mais l'éditeur les propose.
        #expect(!GeneralLayout.standard.columns.contains { $0.kind == .shelf || $0.kind == .clipboard })
        #expect(GeneralLayout.standard.hidden == [.shelf, .clipboard])
    }

    @Test func addColumnsAtEndOfLastPage() {
        var l = GeneralLayout.standard
        l.hide(.mac)
        l.addColumns(for: .macStats)
        #expect(l.columns.last?.kind == .mac)
        #expect(l.columns.last?.page == 1)
        let before = l
        l.addColumns(for: .macStats)
        l.addColumns(for: .weather)
        #expect(l == before)
    }

    @Test func pageIDMapsToDrawerPage() {
        #expect(DrawerPage.library.id == .library)
        #expect(DrawerPage(id: .agents) == .agents)
        #expect(DrawerPage(id: DrawerPageID(rawValue: "x")) == nil)
    }

    // MARK: Test combinatoire

    /// Toute combinaison de cartes, avec chaque taille permise du quota, sur trois hauteurs : chaque carte est
    /// placée une fois, aucune page n'est vide.
    @Test func everyCardSubsetPacksEachCardOnceWithoutEmptyPage() {
        let kinds = DrawerCardKind.allCases
        func height(_ kind: DrawerCardKind) -> CGFloat {
            switch kind {
            case .cpu, .memory, .battery, .network: DrawerSizing.smallCard
            case .today: DrawerSizing.timelineCard(rows: 6)
            case .agents: DrawerSizing.agentsCard(subagentCounts: [2, 0, 1])
            case .quota: DrawerSizing.quotaCard(bars: 2)
            case .shelf: 220
            case .clipboard: 280
            }
        }
        var checked = 0
        for mask in 0..<(1 << kinds.count) {
            let chosen = kinds.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
            for quotaSize in CardCatalog.allowedSizes(of: .quota) {
                let specs = chosen.enumerated().map { i, kind in
                    DrawerCardSpec(
                        id: i, size: kind == .quota ? quotaSize : CardCatalog.defaultSize(of: kind),
                        height: height(kind))
                }
                for available: CGFloat in [300, 500, 836] {
                    let pages = DrawerLayout.pack(specs, availableHeight: available)
                    let ids = pages.flatMap { $0.flatMap { $0.cards.map(\.id) } }
                    #expect(ids.sorted() == Array(0..<specs.count), "masque \(mask), hauteur \(available)")
                    #expect(pages.allSatisfy { !$0.isEmpty && $0.allSatisfy { !$0.cards.isEmpty } })
                    checked += 1
                }
            }
        }
        #expect(checked == (1 << kinds.count) * 2 * 3)
    }
}
