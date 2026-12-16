import CoreGraphics
import Testing

@testable import PhareCore

@Suite("Tiroir : bord de l'écran")
struct EdgeDwellTests {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let mid = CGPoint(x: 1511, y: 491)

    @Test func opensAfterDwellOnRightEdge() {
        var d = EdgeDwell()
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 10) == nil)
        #expect(d.isTiming)
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 10.39) == nil)
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 10.4) == .open)
        // Une seule fois, tant que le pointeur reste.
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 12) == nil)
        #expect(!d.isTiming)
    }

    @Test func leavingTheZoneResets() {
        var d = EdgeDwell()
        _ = d.feed(pointer: mid, screen: screen, side: .right, now: 0)
        #expect(d.feed(pointer: CGPoint(x: 1400, y: 491), screen: screen, side: .right, now: 0.3) == nil)
        #expect(!d.isTiming)
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 0.5) == nil)
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 0.8) == nil)
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 0.9) == .open)
        // Sortir puis revenir permet de rouvrir.
        _ = d.feed(pointer: CGPoint(x: 100, y: 491), screen: screen, side: .right, now: 1)
        _ = d.feed(pointer: mid, screen: screen, side: .right, now: 2)
        #expect(d.feed(pointer: mid, screen: screen, side: .right, now: 2.5) == .open)
    }

    @Test func zoneBoundaries() {
        func zone(_ x: CGFloat, _ y: CGFloat, _ side: DrawerSide = .right) -> Bool {
            EdgeDwell.inZone(pointer: CGPoint(x: x, y: y), screen: screen, side: side)
        }
        #expect(zone(1510, 491))
        #expect(!zone(1509.9, 491))
        #expect(zone(1512, 491))
        // Tout le bord compte, sauf les 40 pt du haut et du bas.
        #expect(zone(1511, screen.maxY - 40))
        #expect(!zone(1511, screen.maxY - 39.5))
        #expect(zone(1511, screen.minY + 40))
        #expect(!zone(1511, screen.minY + 39.5))
        #expect(zone(1511, screen.minY + 120))
        #expect(zone(1511, screen.maxY - 120))
        #expect(zone(2, 491, .left))
        #expect(!zone(3, 491, .left))
        #expect(zone(0, 491, .left))
        #expect(!zone(1511, 491, .left))
        #expect(!EdgeDwell.inZone(pointer: mid, screen: .zero, side: .right))
    }

    @Test func neverInTheCorners() {
        // Les 40 pt du haut (barre des menus) et du bas (coin actif) n'ouvrent jamais le tiroir.
        let short = CGRect(x: 0, y: 0, width: 800, height: 240)
        #expect(EdgeDwell.inZone(pointer: CGPoint(x: 799, y: 200), screen: short, side: .right))
        #expect(!EdgeDwell.inZone(pointer: CGPoint(x: 799, y: 201), screen: short, side: .right))
        #expect(EdgeDwell.inZone(pointer: CGPoint(x: 799, y: 40), screen: short, side: .right))
        #expect(!EdgeDwell.inZone(pointer: CGPoint(x: 799, y: 39), screen: short, side: .right))
    }

    @Test func worksOnOffsetScreens() {
        let second = CGRect(x: -1920, y: 100, width: 1920, height: 1080)
        var d = EdgeDwell()
        let p = CGPoint(x: -1920, y: second.midY)
        _ = d.feed(pointer: p, screen: second, side: .left, now: 0)
        #expect(d.feed(pointer: p, screen: second, side: .left, now: 0.45) == .open)
    }
}

@Suite("Tiroir : cadre")
struct DrawerGeometryTests {
    @Test func frameOnTheRight() {
        let visible = CGRect(x: 0, y: 80, width: 1512, height: 870)
        let f = DrawerGeometry.frame(visibleFrame: visible, side: .right)
        #expect(f == CGRect(x: 1200, y: 92, width: 300, height: 846))
    }

    @Test func frameOnTheLeft() {
        let visible = CGRect(x: 100, y: 0, width: 1000, height: 700)
        let f = DrawerGeometry.frame(visibleFrame: visible, side: .left)
        #expect(f == CGRect(x: 112, y: 12, width: 300, height: 676))
    }

    @Test func hitRectReachesTheEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let f = DrawerGeometry.frame(visibleFrame: screen, side: .right)
        let r = DrawerGeometry.hitRect(frame: f, screen: screen, side: .right)
        #expect(r.contains(CGPoint(x: 1512, y: 491)))
        #expect(!r.contains(CGPoint(x: 1100, y: 491)))
        let l = DrawerGeometry.hitRect(
            frame: DrawerGeometry.frame(visibleFrame: screen, side: .left), screen: screen, side: .left)
        #expect(l.contains(CGPoint(x: 0, y: 491)))
    }

    @Test func pages() {
        #expect(DrawerPage.allCases.map(\.rawValue) == ["overview", "agents", "library"])
        #expect(DrawerPage.overview.title == "Aperçu")
        #expect(DrawerSide.allCases.map(\.rawValue) == ["right", "left"])
    }
}

@Suite("Tiroir : disposition des cartes")
struct DrawerLayoutTests {
    func small(_ id: Int, _ h: CGFloat = 100) -> DrawerCardSpec { .init(id: id, size: .small, height: h) }
    func wide(_ id: Int, _ h: CGFloat = 100) -> DrawerCardSpec { .init(id: id, size: .wide, height: h) }

    @Test func smallCardsPairUp() {
        let rows = DrawerLayout.rows(of: [small(0), small(1), small(2)])
        #expect(rows.map { $0.cards.map(\.id) } == [[0, 1], [2]])
    }

    @Test func wideTakesItsRowAndKeepsOrder() {
        let rows = DrawerLayout.rows(of: [small(0), wide(1), small(2), small(3), wide(4)])
        #expect(rows.map { $0.cards.map(\.id) } == [[0], [1], [2, 3], [4]])
    }

    @Test func rowHeightIsTheTallest() {
        let r = DrawerRow(cards: [small(0, 80), small(1, 120)])
        #expect(r.height == 120)
        #expect(DrawerLayout.height(of: [r, DrawerRow(cards: [wide(2, 50)])]) == CGFloat(120 + 9 + 50))
        #expect(DrawerLayout.height(of: []) == 0)
    }

    @Test func overflowMovesToNextPage() {
        // Rangées de 100 : deux tiennent dans 209 (100 + 9 + 100), pas trois.
        let pages = DrawerLayout.pack([wide(0), wide(1), wide(2)], availableHeight: 209)
        #expect(pages.map { $0.map { $0.cards.map(\.id) } } == [[[0], [1]], [[2]]])
        let tight = DrawerLayout.pack([wide(0), wide(1)], availableHeight: 208)
        #expect(tight.count == 2)
    }

    @Test func tooTallSingleCardStaysAlone() {
        let pages = DrawerLayout.pack([wide(0, 500), small(1), small(2)], availableHeight: 300)
        #expect(pages.map { $0.flatMap(\.cards).map(\.id) } == [[0], [1, 2]])
    }

    @Test func tooTallPairIsSplit() {
        let pages = DrawerLayout.pack([small(0, 500), small(1, 500)], availableHeight: 300)
        #expect(pages.map { $0.flatMap(\.cards).map(\.id) } == [[0], [1]])
    }

    @Test func emptyHasNoPages() {
        #expect(DrawerLayout.pack([], availableHeight: 400).isEmpty)
    }

    @Test func randomizedSweep() {
        var state: UInt64 = 0x1DEA_2026
        func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(n))
        }
        for _ in 0..<3000 {
            let count = next(14)
            let cards = (0..<count).map {
                DrawerCardSpec(id: $0, size: next(3) == 0 ? .wide : .small, height: CGFloat(40 + next(200)))
            }
            let available = CGFloat(60 + next(700))
            let pages = DrawerLayout.pack(cards, availableHeight: available)
            let placed = pages.flatMap { $0.flatMap(\.cards) }.map(\.id)
            #expect(placed == Array(0..<count))
            for page in pages {
                #expect(!page.isEmpty)
                let n = page.flatMap(\.cards).count
                if n > 1 { #expect(DrawerLayout.height(of: page) <= available) }
            }
        }
    }

    @Test func dropHoldWaitsThreeSecondsIfPointerNeverEnters() {
        var hold = DropHold(openedAt: 100)
        let early = hold.shouldClose(pointerInside: false, now: 101)
        let almost = hold.shouldClose(pointerInside: false, now: 102.9)
        let due = hold.shouldClose(pointerInside: false, now: 103)
        #expect(!early)
        #expect(!almost)
        #expect(due)
    }

    @Test func dropHoldClosesAfterPointerEntersThenLeaves() {
        var hold = DropHold(openedAt: 100)
        let entering = hold.shouldClose(pointerInside: true, now: 100.5)
        let staying = hold.shouldClose(pointerInside: true, now: 110)
        let leaving = hold.shouldClose(pointerInside: false, now: 110.1)
        #expect(!entering)
        #expect(!staying)
        #expect(leaving)
    }
}

@Suite("Tiroir : hauteur et pages fusionnées")
struct DrawerMergeTests {
    func sec(_ p: DrawerPageID, _ h: CGFloat, min: CGFloat? = nil) -> DrawerSection {
        .init(page: p, height: h, minHeight: min)
    }

    @Test func exclusiveSectionsKeepTheirOwnScreen() {
        func ex(_ id: String, _ h: CGFloat) -> DrawerSection {
            .init(page: DrawerPageID(rawValue: id), height: h, exclusive: true)
        }
        let a = DrawerPageID(rawValue: "a"), b = DrawerPageID(rawValue: "b")
        let pages = DrawerPages.merge(
            sections: [sec(.overview, 100), ex("a", 50), ex("b", 50), sec(.agents, 80), sec(.library, 80)],
            available: 900)
        #expect(pages == [[.overview], [a], [b], [.agents, .library]])
    }

    @Test func frameFitsContentAndCentersOnPointer() {
        let visible = CGRect(x: 0, y: 80, width: 1512, height: 870)  // cadre max : y 92…938
        let f = DrawerGeometry.frame(visibleFrame: visible, side: .right, height: 400, centerY: 500)
        #expect(f == CGRect(x: 1200, y: 300, width: 300, height: 400))
    }

    @Test func frameIsClampedInsideTheVisibleArea() {
        let visible = CGRect(x: 0, y: 80, width: 1512, height: 870)
        let low = DrawerGeometry.frame(visibleFrame: visible, side: .right, height: 400, centerY: 100)
        #expect(low.minY == 92)
        let high = DrawerGeometry.frame(visibleFrame: visible, side: .left, height: 400, centerY: 940)
        #expect(high.maxY == 938)
        #expect(high.minX == 12)
        let tall = DrawerGeometry.frame(visibleFrame: visible, side: .right, height: 5000, centerY: 500)
        #expect(tall == DrawerGeometry.frame(visibleFrame: visible, side: .right))
    }

    @Test func growingKeepsTheCenterUntilClamped() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let a = DrawerGeometry.frame(visibleFrame: visible, side: .right, height: 200, centerY: 400)
        let b = DrawerGeometry.frame(visibleFrame: visible, side: .right, height: 300, centerY: 400)
        #expect(a.midY == 400 && b.midY == 400)
    }

    @Test func overviewAndQuotaShareAPage() {
        let pages = DrawerPages.merge(sections: [sec(.overview, 400), sec(.agents, 80)], available: 600)
        #expect(pages == [[.overview, .agents]])
    }

    @Test func tallOverviewKeepsQuotaApart() {
        // 400 + 9 + 80 = 489 > 480
        let pages = DrawerPages.merge(sections: [sec(.overview, 400), sec(.agents, 80)], available: 480)
        #expect(pages == [[.overview], [.agents]])
    }

    @Test func libraryGetsItsOwnPageUnlessOverviewIsTiny() {
        let lib = sec(.library, 900, min: DrawerPages.libraryMinimum)
        #expect(DrawerPages.merge(sections: [sec(.overview, 400), lib], available: 600) == [[.overview], [.library]])
        #expect(DrawerPages.merge(sections: [sec(.overview, 300), lib], available: 600) == [[.overview, .library]])
        #expect(DrawerPages.merge(sections: [sec(.overview, 300), lib], available: 568) == [[.overview], [.library]])
    }

    @Test func singleTooTallSectionStaysAlone() {
        let pages = DrawerPages.merge(sections: [sec(.overview, 900), sec(.agents, 80)], available: 600)
        #expect(pages == [[.overview], [.agents]])
        #expect(DrawerPages.merge(sections: [], available: 600).isEmpty)
    }

    @Test func commonHeightIsTheTallestPageCappedByTheScreen() {
        #expect(DrawerPages.commonHeight(pageHeights: [250, 560, 300], available: 700) == 560)
        // Plafonnée à la place de l'écran.
        #expect(DrawerPages.commonHeight(pageHeights: [250, 900], available: 700) == 700)
        // Ne dépend pas de la page affichée : seule la liste des hauteurs compte, dans n'importe quel ordre.
        #expect(
            DrawerPages.commonHeight(pageHeights: [300, 560, 250], available: 700)
                == DrawerPages.commonHeight(pageHeights: [560, 250, 300], available: 700))
        #expect(DrawerPages.commonHeight(pageHeights: [], available: 700) == 0)
        #expect(DrawerPages.commonHeight(pageHeights: [200], available: -5) == 0)
    }

    @Test func moreAgrees() {
        #expect(DrawerText.more(1) == "+ 1 autre" && DrawerText.more(3) == "+ 3 autres")
    }

    @Test func libraryHeightBounds() {
        #expect(DrawerPages.libraryHeight(content: 100, room: 700) == 260)
        #expect(DrawerPages.libraryHeight(content: 400, room: 700) == 400)
        #expect(DrawerPages.libraryHeight(content: 900, room: 700) == 700)
        #expect(DrawerPages.libraryHeight(content: 400, room: 200) == 200)
    }

    @Test func randomizedSweep() {
        var state: UInt64 = 0x71_20_26
        func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(n))
        }
        for _ in 0..<3000 {
            let count = next(4)
            let order = Array(DrawerPage.allCases.map(\.id).prefix(count))
            let sections = order.map { p -> DrawerSection in
                let h = CGFloat(30 + next(700))
                return p == .library ? sec(p, h, min: min(h, DrawerPages.libraryMinimum)) : sec(p, h)
            }
            let available = CGFloat(100 + next(800))
            let pages = DrawerPages.merge(sections: sections, available: available)
            #expect(pages.flatMap { $0 } == order)
            #expect(pages.count <= sections.count)
            #expect(pages.allSatisfy { !$0.isEmpty })
            for page in pages where page.count > 1 {
                let hs = page.map { p in sections.first { $0.page == p }!.minHeight }
                #expect(hs.reduce(0, +) + DrawerLayout.spacing * CGFloat(hs.count - 1) <= available)
            }
            // Optimal : deux pages voisines ne pourraient pas se fondre en une.
            for (a, b) in zip(pages, pages.dropFirst()) {
                let hs = (a + [b[0]]).map { p in sections.first { $0.page == p }!.minHeight }
                #expect(hs.reduce(0, +) + DrawerLayout.spacing * CGFloat(hs.count - 1) > available)
            }
        }
    }
}

@Suite struct DrawerPagingTests {
    @Test func swipeLeftGoesForwardRightGoesBack() {
        #expect(DrawerPaging.target(current: 0, count: 3, swipe: .left) == 1)
        #expect(DrawerPaging.target(current: 2, count: 3, swipe: .right) == 1)
    }

    @Test func stopsAtTheEndsAndIgnoresVertical() {
        #expect(DrawerPaging.target(current: 2, count: 3, swipe: .left) == nil)
        #expect(DrawerPaging.target(current: 0, count: 3, swipe: .right) == nil)
        #expect(DrawerPaging.target(current: 1, count: 3, swipe: .up) == nil)
        #expect(DrawerPaging.target(current: 0, count: 1, swipe: .left) == nil)
    }
}
