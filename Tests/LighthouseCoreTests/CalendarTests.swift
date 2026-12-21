import CoreGraphics
import Foundation
import PhareCore
import Testing

@testable import LighthouseCore

@Suite("Page Calendrier")
struct CalendarTests {
    func ctx(
        _ snapshot: LHSnapshot?, status: FeedStatus = .live, privacy: LHPrivacy = .open, now: Date = Clock.now,
        height: CGFloat = 700
    ) -> LHPlan.Context {
        .init(
            snapshot: snapshot, status: status, privacy: privacy, now: now, availableHeight: height,
            calendar: Clock.calendar, locale: Clock.locale)
    }

    func item(
        _ id: String, _ kind: LHCalendarKind = .appointment, _ start: String, _ end: String? = nil,
        allDay: Bool = false, place: String = "", sensitive: Bool = false
    ) -> LHCalendarItem {
        LHCalendarItem(
            id: id, kind: kind, title: "T-\(id)", start: Clock.date(start), end: end.map(Clock.date),
            isAllDay: allDay, place: place, isSensitive: sensitive)
    }

    /// Un rendez-vous (par défaut).
    func item(
        _ id: String, _ start: String, _ end: String? = nil, allDay: Bool = false, place: String = "",
        sensitive: Bool = false
    ) -> LHCalendarItem {
        item(id, .appointment, start, end, allDay: allDay, place: place, sensitive: sensitive)
    }

    func snapshot(_ items: [LHCalendarItem]) -> LHSnapshot { LHSnapshot(calendar: LHCalendar(items: items)) }

    func timeline(_ cards: [LHCard]) throws -> LHTimeline {
        guard case .timeline(let t)? = cards.first?.kind else {
            Issue.record("pas de frise")
            throw MissingFixture()
        }
        return t
    }

    func list(_ cards: [LHCard]) -> [LHListItem] {
        for card in cards { if case .list(let items) = card.kind { return items } }
        return []
    }

    func headers(_ items: [LHListItem]) -> [String] {
        items.compactMap { if case .header(let t, _) = $0 { t } else { nil } }
    }

    func rows(_ items: [LHListItem]) -> [LHRow] {
        items.compactMap { if case .row(let r) = $0 { r } else { nil } }
    }

    // MARK: Contrat

    @Test func decodesTheFixture() throws {
        let items = try #require(try Fixture.snapshot().calendar).items
        #expect(items.map(\.id) == ["EV-EXEMPLE-1", "EV-EXEMPLE-P1", "TACHE-EXEMPLE-1", "EV-EXEMPLE-3"])
        #expect(items.map(\.kind) == [.appointment, .block, .deadline, .appointment])
        #expect(items[0].place == "Salle B" && items[0].end == Clock.date("2030-03-12T18:00:00+01:00"))
        #expect(items[2].end == nil && items[3].isAllDay && !items[0].isSensitive)
    }

    @Test func decodingIsTolerant() throws {
        let raw = """
            {"calendrier": {"elements": [
              {"id": "a", "type": "futur", "titre": "Inconnu", "debut": "2030-03-12T10:00:00+01:00"},
              {"id": "b", "type": "rendez_vous", "titre": "Sans sensible", "debut": "2030-03-12T10:00:00+01:00"},
              {"id": "c", "type": "bloc", "titre": "Sans début"}]}}
            """
        let s = try LHSnapshot.decode(Data(raw.utf8))
        #expect(s.calendar?.items.map(\.id) == ["b"])
        #expect(s.calendar?.items[0].isSensitive == true)
        #expect(try LHSnapshot.decode(Data(#"{"version": 1}"#.utf8)).calendar == nil)
        #expect(try LHSnapshot.decode(Data(#"{"calendrier": 3}"#.utf8)).calendar == nil)
    }

    @Test func anOlderServerHasNoCalendarPage() {
        #expect(LHPlan.calendar(ctx(LHSnapshot())).isEmpty)
        #expect(LHPlan.calendar(ctx(nil)).isEmpty)
    }

    @Test func shiftedMovesTheCalendar() throws {
        let s = try Fixture.snapshot()
        let moved = s.shifted(by: 3600)
        #expect(moved.calendar?.items[0].start == s.calendar?.items[0].start.addingTimeInterval(3600))
        #expect(moved.calendar?.items[0].end == s.calendar?.items[0].end?.addingTimeInterval(3600))
        #expect(moved.calendar?.items[2].end == nil)
    }

    // MARK: Frise

    @Test func friezeFromTheHourToTheLastItem() throws {
        let cards = LHPlan.calendar(ctx(try Fixture.snapshot()))
        let t = try timeline(cards)
        // 16:07 → la frise commence à 16:00 ; le bloc de Portal finit à 21:30 → jusqu'à 22:00 : 6 heures, dont 18 h,
        // 19 h et 20 h (vides, plus de 2 h) resserrées en une plage.
        #expect(t.ticks.map(\.text) == ["16:00", "17:00", "21:00"])
        #expect(t.gaps.count == 1 && t.gaps[0].height == LHPlan.gapHeight)
        let h = t.hourHeight
        #expect(abs(t.bodyHeight - (3 * h + LHPlan.gapHeight)) < 0.001)
        #expect(t.banner.isEmpty && t.marks.isEmpty)
        let course = t.blocks[0], russe = t.blocks[1]
        #expect(course.title == "Cours d'exemple" && !course.isPortalBlock && course.opensCalendar)
        #expect(abs(course.y - 0.5 * h) < 0.001 && abs(course.height - 1.5 * h) < 0.001)
        #expect(course.place == "Salle B" && course.timeText == "16:30")
        // 21:00 vient juste après la plage resserrée.
        #expect(russe.isPortalBlock && abs(russe.y - (2 * h + LHPlan.gapHeight)) < 0.001)
        #expect(russe.height == max(LHSizing.minBlock, 0.5 * h))
        #expect(abs((t.nowY ?? 0) - 7.0 / 60 * h) < 0.001)
        #expect(cards[0].height == LHSizing.chrome + t.contentHeight && cards[0].label == "Aujourd'hui")
        #expect(t.contentHeight == LHSizing.friezeInset + t.bodyHeight)
    }

    @Test func friezeEndsAtLeastAtNinePmAndAtMostAtMidnight() throws {
        let morning = LHPlan.calendar(
            ctx(
                snapshot([item("a", "2030-03-12T10:30:00+01:00", "2030-03-12T11:00:00+01:00")]),
                now: Clock.date("2030-03-12T10:07:00+01:00")))
        // 10:00 … 20:00, jusqu'à 21:00 : seule la première heure est gardée, les 10 autres sont resserrées.
        let m = try timeline(morning)
        #expect(m.ticks.map(\.text) == ["10:00"] && m.gaps.count == 1)
        #expect(m.gaps[0].text == "10 h libres" && abs(m.gaps[0].y - m.hourHeight) < 0.001)

        let night = LHPlan.calendar(
            ctx(
                snapshot([item("b", "2030-03-12T22:45:00+01:00", "2030-03-13T01:30:00+01:00")]),
                now: Clock.date("2030-03-12T22:30:00+01:00")))
        let t = try timeline(night)
        #expect(t.ticks.map(\.text) == ["22:00", "23:00"])  // coupée à minuit
        #expect(t.blocks[0].y + t.blocks[0].height <= t.bodyHeight + 0.001)
    }

    @Test func friezeStartsAtTheRoundedHourAndClipsARunningEvent() throws {
        let s = snapshot([item("a", "2030-03-12T14:00:00+01:00", "2030-03-12T17:00:00+01:00")])
        let t = try timeline(LHPlan.calendar(ctx(s, now: Clock.date("2030-03-12T16:40:00+01:00"))))
        #expect(t.ticks.first?.text == "16:00")
        #expect(t.blocks[0].y == 0 && abs(t.blocks[0].height - t.hourHeight) < 0.001)
        // Fini avant l'heure de départ de la frise : absent.
        let over = snapshot([item("b", "2030-03-12T14:00:00+01:00", "2030-03-12T15:30:00+01:00")])
        #expect(
            LHPlan.calendar(ctx(over, now: Clock.date("2030-03-12T16:40:00+01:00"))).first?.kind
                == .text("Rien à l'agenda ces sept jours."))
    }

    @Test func deadlinesAreMarksOnTheirHourLine() throws {
        let s = snapshot([
            item("e", .deadline, "2030-03-12T18:00:00+01:00"), item("f", .deadline, "2030-03-12T15:00:00+01:00"),
            item("g", .appointment, "2030-03-12T17:00:00+01:00", "2030-03-12T17:30:00+01:00"),
        ])
        let t = try timeline(LHPlan.calendar(ctx(s)))
        #expect(t.marks.map(\.id) == ["e"] && t.marks[0].timeText == "18:00")
        #expect(abs(t.marks[0].y - 2 * t.hourHeight) < 0.001)
        #expect(t.blocks.map(\.id) == ["g"])
    }

    @Test func overlappingBlocksShareTheWidth() throws {
        let s = snapshot([
            item("a", .appointment, "2030-03-12T16:30:00+01:00", "2030-03-12T17:30:00+01:00"),
            item("b", .block, "2030-03-12T17:00:00+01:00", "2030-03-12T18:00:00+01:00"),
            item("c", .appointment, "2030-03-12T18:00:00+01:00", "2030-03-12T19:00:00+01:00"),
        ])
        let t = try timeline(LHPlan.calendar(ctx(s)))
        let byID = Dictionary(uniqueKeysWithValues: t.blocks.map { ($0.id, $0) })
        #expect(byID["a"]?.column == 0 && byID["a"]?.columns == 2)
        #expect(byID["b"]?.column == 1 && byID["b"]?.columns == 2)
        #expect(byID["c"]?.column == 0 && byID["c"]?.columns == 1)
    }

    @Test func allDayItemsOfTodayGoInTheBanner() throws {
        let s = snapshot([
            item("a", .appointment, "2030-03-10T00:00:00+01:00", "2030-03-14T23:59:59+01:00", allDay: true),
            item("b", .appointment, "2030-03-12T10:00:00+01:00", "2030-03-12T11:00:00+01:00"),
            item("c", .appointment, "2030-03-12T18:00:00+01:00", "2030-03-12T19:00:00+01:00"),
        ])
        let cards = LHPlan.calendar(ctx(s))
        #expect(try timeline(cards).banner == ["T-a"])
        // Déjà dans le bandeau : pas répétée dans la liste des jours suivants.
        #expect(list(cards).isEmpty)
        // Seulement des journées entières : bandeau sans frise.
        let only = try timeline(LHPlan.calendar(ctx(snapshot([s.calendar!.items[0]]))))
        #expect(only.ticks.isEmpty && only.bodyHeight == 0 && only.contentHeight == LHSizing.bannerLine)
    }

    @Test func manyAllDayItemsFoldIntoMoreInTheBanner() throws {
        let s = snapshot(
            (1...5).map {
                item("d\($0)", .appointment, "2030-03-12T00:00:00+01:00", "2030-03-12T23:59:59+01:00", allDay: true)
            }
                + [item("x", .appointment, "2030-03-12T18:00:00+01:00", "2030-03-12T19:00:00+01:00")])
        #expect(try timeline(LHPlan.calendar(ctx(s))).banner == ["T-d1", "T-d2", "+ 3 autres"])
    }

    @Test func nothingLeftTodayIsASentence() {
        let s = snapshot([item("a", "2030-03-13T10:00:00+01:00", "2030-03-13T11:00:00+01:00")])
        let cards = LHPlan.calendar(ctx(s))
        #expect(cards[0].kind == .text("Rien d'autre aujourd'hui.") && cards.count == 2)
        #expect(LHPlan.calendar(ctx(snapshot([]))).first?.kind == .text("Rien à l'agenda ces sept jours."))
    }

    // MARK: Les jours suivants

    @Test func upcomingDaysAreGroupedAndLabelled() throws {
        let items = list(LHPlan.calendar(ctx(try Fixture.snapshot())))
        #expect(headers(items) == ["Demain", "Sam. 16"])
        let r = rows(items)
        #expect(r[0].time == "12:00" && r[0].title == "Rendre le devoir d'exemple" && !r[0].opensCalendar)
        #expect(r[1].time == "" && r[1].title == "Vacances d'exemple" && r[1].detail == "Sam. 16 → 30 mars")
        #expect(r[1].opensCalendar)
    }

    @Test func aMultiDayItemAppearsOnceAtItsFirstVisibleDay() {
        let s = snapshot([
            item("m", .appointment, "2030-03-14T00:00:00+01:00", "2030-03-17T23:59:59+01:00", allDay: true),
            item("t", .appointment, "2030-03-14T09:30:00+01:00", "2030-03-14T10:00:00+01:00", place: "Salle 2"),
            item("j", .appointment, "2030-03-14T00:00:00+01:00", "2030-03-14T23:59:59+01:00", allDay: true),
        ])
        let items = list(LHPlan.calendar(ctx(s)))
        #expect(headers(items) == ["Jeu. 14"])  // jours 15 à 17 : rien d'autre, donc omis
        let r = rows(items)
        #expect(r.map(\.title) == ["T-m", "T-j", "T-t"])  // journées entières d'abord
        #expect(r[0].detail == "Jeu. 14 → 17 mars" && r[1].detail == "Journée")
        #expect(r[2].time == "09:30" && r[2].detail == "Salle 2")
    }

    @Test func onlySixDaysAfterTodayAreListed() {
        let s = snapshot([
            item("six", .appointment, "2030-03-18T10:00:00+01:00", "2030-03-18T11:00:00+01:00"),
            item("sept", .appointment, "2030-03-19T10:00:00+01:00", "2030-03-19T11:00:00+01:00"),
            item("hier", .appointment, "2030-03-11T10:00:00+01:00", "2030-03-11T11:00:00+01:00"),
        ])
        #expect(rows(list(LHPlan.calendar(ctx(s)))).map(\.title) == ["T-six"])
    }

    @Test func dayLabels() {
        let now = Clock.now
        func label(_ d: String) -> String {
            LHFormat.shortDayLabel(Clock.date(d), now: now, calendar: Clock.calendar, locale: Clock.locale)
        }
        #expect(label("2030-03-13T09:00:00+01:00") == "Demain")
        #expect(label("2030-03-15T09:00:00+01:00") == "Ven. 15")
        #expect(
            LHFormat.dayMonth(Clock.date("2030-04-03T00:00:00+02:00"), calendar: Clock.calendar, locale: Clock.locale)
                == "3 avr.")
    }

    // MARK: Hauteur

    @Test func theListIsCutWithMoreAndEverythingFitsTheHeight() throws {
        var items: [LHCalendarItem] = [item("a", "2030-03-12T16:30:00+01:00", "2030-03-12T17:30:00+01:00")]
        for day in 13...16 {
            for h in 8...11 {
                items.append(
                    item(
                        "\(day)-\(h)", "2030-03-\(day)T\(String(format: "%02d", h)):00:00+01:00",
                        "2030-03-\(day)T\(String(format: "%02d", h)):30:00+01:00"))
            }
        }
        for height in [260, 320, 400, 700] as [CGFloat] {
            let cards = LHPlan.calendar(ctx(snapshot(items), height: height))
            let total = cards.reduce(0) { $0 + $1.height } + CGFloat(cards.count - 1) * DrawerLayout.spacing
            #expect(total <= height, "hauteur \(height) : \(total)")
            let shown = list(cards)
            let hidden = shown.compactMap { i -> Int? in
                if case .more(let t) = i { Int(t.dropFirst(2).prefix { $0.isNumber }) } else { nil }
            }
            #expect(rows(shown).count + (hidden.first ?? 0) == 16)
            if height < 400 { #expect(hidden.count == 1 && hidden[0] > 0) }
            if case .header? = shown.dropLast().last { Issue.record("en-tête seul avant « + N autres »") }
        }
        // Tout tient : pas de « + N autres ».
        let roomy = list(LHPlan.calendar(ctx(snapshot(Array(items.prefix(3))), height: 700)))
        #expect(!roomy.contains { if case .more = $0 { true } else { false } })
    }

    @Test func theFriezeScaleShrinksWithTheHeight() throws {
        let s = snapshot([item("a", "2030-03-12T16:30:00+01:00", "2030-03-12T17:30:00+01:00")])
        let tall = try timeline(LHPlan.calendar(ctx(s, height: 700)))
        let short = try timeline(LHPlan.calendar(ctx(s, height: 100)))
        #expect(tall.hourHeight == 36 && short.hourHeight == 16)
    }

    // MARK: Plages vides resserrées

    @Test func emptyRunsLongerThanTwoHoursAreCollapsedAnywhere() {
        func runs(_ busy: [(Double, Double)], hours: Int = 12) -> [Range<Int>] {
            LHPlan.emptyRuns(busy: busy, hours: hours, longerThan: 2).map(\.range)
        }
        #expect(runs([(3, 4)], hours: 6).isEmpty)  // deux trous de 2 h : gardés
        #expect(runs([(3, 4), (6.5, 7)], hours: 8) == [4..<6])  // 2 h 30 entre les deux
        #expect(runs([(4, 5)], hours: 5) == [1..<4])  // entre l'heure de départ et le premier élément
        #expect(runs([(1, 2)], hours: 6) == [2..<6])  // jusqu'à la fin de la frise
        #expect(runs([(1, 1.5), (5, 6)], hours: 6) == [2..<5])  // 1 h 30 → 5 h : 3 h 30 d'écart
        // Ne commence pas sur une heure pile : 12 h 40 → 15 h 42 (3 h 02) ; seules les heures pleines se resserrent.
        let found = LHPlan.emptyRuns(busy: [(1, 2.67), (5.7, 6.5)], hours: 7, longerThan: 2)
        #expect(found.map(\.range) == [3..<5] && abs(found[0].empty - 3.03) < 0.001)
    }

    @Test func aGapBetweenTwoItemsIsCollapsedEvenOffTheHour() throws {
        // Maintenant 10 h 07 ; cours jusqu'à 12 h 40 ; Russe à 15 h 42 : 3 h 02 vides entre les deux.
        let s = snapshot([
            item("a", "2030-03-12T11:12:00+01:00", "2030-03-12T12:40:00+01:00"),
            item("b", .block, "2030-03-12T15:42:00+01:00", "2030-03-12T16:15:00+01:00"),
        ])
        let t = try timeline(LHPlan.calendar(ctx(s, now: Clock.date("2030-03-12T10:07:00+01:00"))))
        #expect(t.ticks.map(\.text) == ["10:00", "11:00", "12:00", "15:00", "16:00"])
        #expect(t.gaps.map(\.text) == ["3 h libres", "5 h libres"])
        #expect(t.blocks.allSatisfy { $0.y >= 0 && $0.y + $0.height <= t.bodyHeight + 0.001 })
    }

    @Test func aCollapsedRunKeepsEveryItemInPlaceAndTheScaleMonotone() throws {
        let s = snapshot([
            item("a", "2030-03-12T16:30:00+01:00", "2030-03-12T17:30:00+01:00"),
            item("b", .deadline, "2030-03-12T21:00:00+01:00"),
            item("c", "2030-03-12T21:00:00+01:00", "2030-03-12T22:00:00+01:00"),
        ])
        let t = try timeline(LHPlan.calendar(ctx(s)))
        // 18 h, 19 h, 20 h vides : resserrées ; 21 h occupée (échéance et rendez-vous) : gardée.
        #expect(t.ticks.map(\.text) == ["16:00", "17:00", "21:00"])
        let ys = t.ticks.map(\.y)
        #expect(ys == ys.sorted() && abs(ys[2] - (ys[1] + t.hourHeight + LHPlan.gapHeight)) < 0.001)
        #expect(t.gaps[0].y == ys[1] + t.hourHeight)
        for block in t.blocks { #expect(block.y >= 0 && block.y + block.height <= t.bodyHeight + 0.001) }
        #expect(abs(t.marks[0].y - ys[2]) < 0.001 && abs(t.blocks[1].y - ys[2]) < 0.001)
    }

    @Test func aBusyDayIsNotCollapsed() throws {
        let s = snapshot([item("a", "2030-03-12T16:30:00+01:00", "2030-03-12T21:30:00+01:00")])
        let t = try timeline(LHPlan.calendar(ctx(s)))
        #expect(t.gaps.isEmpty && t.ticks.count == 6 && t.bodyHeight == 6 * t.hourHeight)
    }

    @Test func friezeLeavesRoomAboveTheFirstHour() throws {
        let t = try timeline(LHPlan.calendar(ctx(try Fixture.snapshot())))
        #expect(LHSizing.friezeInset >= 8 && t.ticks[0].y == 0)
        #expect(t.contentHeight - t.bodyHeight == LHSizing.friezeInset)
    }

    // MARK: Textes

    @Test func moreAgreesInNumber() {
        #expect(DrawerText.more(1) == "+ 1 autre")
        #expect(DrawerText.more(2) == "+ 2 autres")
        #expect(DrawerText.more(12) == "+ 12 autres")
    }

    // MARK: Discrétion

    @Test func sensitiveItemsAreMaskedAndCounted() throws {
        let s = snapshot([
            item("a", "2030-03-12T16:30:00+01:00", "2030-03-12T17:30:00+01:00", sensitive: true),
            item("b", "2030-03-12T18:00:00+01:00", "2030-03-12T19:00:00+01:00"),
            item("c", "2030-03-14T10:00:00+01:00", "2030-03-14T11:00:00+01:00", sensitive: true),
        ])
        let cards = LHPlan.calendar(ctx(s, privacy: LHPrivacy(maskReason: .screenSharing)))
        #expect(try timeline(cards).blocks.map(\.id) == ["b"])
        #expect(list(cards).isEmpty)
        #expect(cards.last?.kind == .note("2 éléments masqués pendant le partage d'écran"))
        let discreet = LHPlan.calendar(ctx(s, privacy: LHPrivacy(maskReason: .discreetMode)))
        #expect(discreet.last?.kind == .note("2 éléments masqués en mode discret"))
        #expect(try timeline(LHPlan.calendar(ctx(s))).blocks.map(\.id) == ["a", "b"])
    }

    // MARK: États, fraîcheur

    @Test func statesComeFromTheCalendarPage() {
        #expect(LHPlan.calendar(ctx(nil, status: .notPaired)).first?.label == "Lighthouse")
        #expect(LHPlan.calendar(ctx(nil, status: .loading)).first?.kind == .text("Lecture de Portal…"))
    }

    @Test func offlineDatesTheCardsAndAddsTheNote() throws {
        let cards = LHPlan.calendar(
            ctx(try Fixture.snapshot(), status: .offline(lastSeen: Clock.date("2030-03-12T15:40:00+01:00"))))
        #expect(cards.first?.seen?.hasSuffix("vu à 15:40") == true)  // précédé du second fuseau de la fixture
        #expect(cards.last?.kind == .note("Le cerveau ne répond pas · Phare continue seul"))
    }

    // MARK: Aperçu

    @Test func aFinishedAppointmentLeavesRoomForTheNextOneInTheOverview() throws {
        var s = try Fixture.snapshot()
        s.today.following[0].leaveAt = Clock.date("2030-03-12T18:40:00+01:00")
        let cards = LHPlan.overview(ctx(s, now: Clock.date("2030-03-12T18:10:00+01:00")))
        guard case .next(let next)? = cards.first(where: { if case .next = $0.kind { true } else { false } })?.kind
        else {
            Issue.record("pas de carte Prochain")
            return
        }
        #expect(next.title == "Atelier d'exemple" && next.time == "19:00" && next.leave == "Pars à 18:40")
    }
}
