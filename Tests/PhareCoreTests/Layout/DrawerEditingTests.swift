import CoreGraphics
import Foundation
import Testing

@testable import PhareCore

@Suite("Édition de l'Aperçu, pages et choix des fonctions")
struct DrawerEditingTests {
    let allEnabled: (Feature) -> Bool = { _ in true }

    @Test func removeAndAddCard() {
        var s = DrawerSetup.standard
        s.removeCard(.battery)
        #expect(s.overviewCards.map(\.kind) == [.cpu, .memory, .network])
        #expect(s.availableCardsToAdd(isEnabled: allEnabled) == [.battery, .shelf, .clipboard])
        let added = s.addCard(.battery)
        #expect(added)
        #expect(s.overviewCards.last?.kind == .battery)
        // Une carte déjà là ne se double pas.
        let again = s.addCard(.battery)
        #expect(!again)
        #expect(s.overviewCards.filter { $0.kind == .battery }.count == 1)
    }

    @Test func moveCard() {
        var s = DrawerSetup.standard
        s.addCard(.clipboard)
        s.moveCard(.clipboard, before: .cpu)
        #expect(s.overviewCards.map(\.kind) == [.clipboard, .cpu, .memory, .battery, .network])
        s.moveCard(.clipboard, before: nil)
        #expect(s.overviewCards.last?.kind == .clipboard)
        // Sur elle-même, ou une carte absente : rien ne bouge.
        let before = s
        s.moveCard(.cpu, before: .cpu)
        s.moveCard(.quota, before: .cpu)
        #expect(s == before)
    }

    @Test func toggleSizeOnlyForTwoSizes() {
        var s = DrawerSetup.standard
        s.addCard(.quota)
        #expect(s.overviewCards.last?.size == .wide)
        s.toggleSize(of: .quota)
        #expect(s.overviewCards.last?.size == .small)
        s.toggleSize(of: .quota)
        #expect(s.overviewCards.last?.size == .wide)
        let before = s
        s.toggleSize(of: .cpu)
        s.toggleSize(of: .shelf)
        #expect(s == before)
        #expect(s == s.validated())
    }

    @Test func pagesOrderAndSwitch() {
        var s = DrawerSetup.standard
        s.movePage(.library, before: .overview)
        #expect(s.enabledPages == [.library, .overview, .agents])
        s.movePage(.library, before: nil)
        #expect(s.enabledPages == [.overview, .agents, .library])
        s.setPage(.agents, enabled: false)
        #expect(s.enabledPages == [.overview, .library])
        #expect(!s.hasNoPage)
        s.setPage(.overview, enabled: false)
        s.setPage(.library, enabled: false)
        #expect(s.hasNoPage)
        #expect(s.availablePages(isEnabled: allEnabled).isEmpty)
        #expect(s == s.validated())
    }

    @Test func historyUndoesInReverseOrder() {
        var history = EditHistory<DrawerSetup>()
        var s = DrawerSetup.standard
        let start = s
        func edit(_ change: (inout DrawerSetup) -> Void) {
            let before = s
            change(&s)
            history.record(before: before, after: s)
        }
        edit { $0.removeCard(.cpu) }
        edit { $0.removeCard(.memory) }
        // Une modification sans effet ne s'empile pas.
        edit { $0.removeCard(.memory) }
        #expect(history.states.count == 2)
        let afterFirst = history.states[1]
        #expect(history.undo() == afterFirst)
        #expect(history.undo() == start)
        #expect(history.undo() == nil)
        #expect(!history.canUndo)
        edit { $0.removeCard(.cpu) }
        history.clear()
        #expect(!history.canUndo)
    }

    @Test func historyIsBounded() {
        var history = EditHistory<Int>()
        for i in 0..<(EditHistory<Int>.limit + 10) { history.record(before: i, after: i + 1) }
        #expect(history.states.count == EditHistory<Int>.limit)
        #expect(history.undo() == EditHistory<Int>.limit + 9)
    }

    @Test func featureChoices() {
        #expect(FeatureChoice.allowed(for: .music) == [.island, .hidden])
        #expect(FeatureChoice.allowed(for: .shelf) == [.island, .drawer, .hidden])
        #expect(FeatureChoice.current(placement: .drawer, enabled: true) == .drawer)
        #expect(FeatureChoice.current(placement: .drawer, enabled: false) == .hidden)
        #expect(FeatureChoice.current(placement: .island, enabled: true) == .island)
        #expect(FeatureChoice.hidden.placement == nil)
    }

    @Test func editorHeightIsCappedByRoom() {
        let rows = DrawerLayout.rows(of: [
            DrawerCardSpec(id: 0, size: .small, height: 92), DrawerCardSpec(id: 1, size: .small, height: 92),
            DrawerCardSpec(id: 2, size: .wide, height: 100),
        ])
        let natural =
            DrawerLayout.height(of: rows) + DrawerLayout.spacing + DrawerSizing.editAddTile
            + 2 * DrawerSizing.editInset
        #expect(DrawerSizing.overviewEditor(rows: rows, availableHeight: 1000) == natural)
        #expect(DrawerSizing.overviewEditor(rows: rows, availableHeight: 150) == 150)
        // Aperçu vide : il reste la tuile « Ajouter ».
        #expect(
            DrawerSizing.overviewEditor(rows: [], availableHeight: 1000)
                == DrawerSizing.editAddTile + 2 * DrawerSizing.editInset)
    }
}
