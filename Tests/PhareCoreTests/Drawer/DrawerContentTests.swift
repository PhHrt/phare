import CoreGraphics
import Foundation
import Testing

@testable import PhareCore

@Suite("Contenu du tiroir")
struct DrawerContentTests {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }()
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 14, minute: 0))! }

    func at(_ h: Int, _ m: Int = 0, day: Int = 5) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }
    func event(_ id: String, _ s: Date, _ e: Date, allDay: Bool = false) -> AgendaEvent {
        AgendaEvent(id: id, title: id, start: s, end: e, isAllDay: allDay)
    }

    @Test func timelineKeepsRestOfDayInOrder() {
        let events = [
            event("passé", at(9), at(10)),
            event("plus tard", at(16), at(17)),
            event("en cours", at(13, 30), at(14, 30)),
            event("demain", at(9, day: 6), at(10, day: 6)),
            event("férié", at(0), at(23, 59), allDay: true),
        ]
        let items = DrawerTimeline.items(events: events, flight: nil, tasks: [], now: now, calendar: calendar)
        #expect(items.map(\.id) == ["event-en cours", "event-plus tard"])
        #expect(items[0] == .event(events[2], inProgress: true))
        #expect(items[1] == .event(events[1], inProgress: false))
    }

    @Test func flightOnlyWhenToday() {
        let today = FlightBriefing(title: "Vol", start: at(15), end: at(16), aerodrome: "LFPN")
        let tomorrow = FlightBriefing(title: "Vol", start: at(15, day: 6), end: at(16, day: 6), aerodrome: "LFPN")
        let over = FlightBriefing(title: "Vol", start: at(9), end: at(10), aerodrome: "LFPN")
        #expect(
            DrawerTimeline.items(events: [], flight: today, tasks: [], now: now, calendar: calendar).map(\.id) == [
                "flight"
            ])
        #expect(DrawerTimeline.items(events: [], flight: tomorrow, tasks: [], now: now, calendar: calendar).isEmpty)
        #expect(DrawerTimeline.items(events: [], flight: over, tasks: [], now: now, calendar: calendar).isEmpty)
    }

    @Test func remindersAreTimedTodayAndLimitedToTwo() {
        func task(_ id: String, _ due: Date?, timed: Bool = true) -> AgendaTask {
            AgendaTask(id: id, title: id, due: due, hasTime: timed)
        }
        let tasks = [
            task("c", at(20)), task("a", at(15)), task("sans heure", at(0), timed: false),
            task("b", at(17)), task("passé", at(8)), task("demain", at(9, day: 6)), task("sans échéance", nil),
        ]
        let items = DrawerTimeline.items(events: [], flight: nil, tasks: tasks, now: now, calendar: calendar)
        #expect(items.map(\.id) == ["reminder-a", "reminder-b"])
    }

    @Test func mixedOrderAndCap() {
        let events = (0..<8).map { event("e\($0)", at(14, 10 + $0), at(15)) }
        let flight = FlightBriefing(title: "Vol", start: at(14, 5), end: at(15), aerodrome: "LFPN")
        let items = DrawerTimeline.items(events: events, flight: flight, tasks: [], now: now, calendar: calendar)
        #expect(items.count == DrawerTimeline.maxRows)
        #expect(items.first?.id == "flight")
    }

    @Test func heightsGrowWithContent() {
        #expect(DrawerSizing.timelineCard(rows: 0) == DrawerSizing.cardChrome + DrawerSizing.emptyRow)
        #expect(DrawerSizing.timelineCard(rows: 1) == DrawerSizing.cardChrome + DrawerSizing.timelineRow)
        #expect(DrawerSizing.timelineCard(rows: 3) == DrawerSizing.cardChrome + 3 * 22 + 2 * 6)
        #expect(DrawerSizing.agentsCard(subagentCounts: []) == DrawerSizing.cardChrome + DrawerSizing.emptyRow)
        #expect(DrawerSizing.agentsCard(subagentCounts: [0]) == DrawerSizing.cardChrome + 32)
        #expect(DrawerSizing.agentsCard(subagentCounts: [2, 0]) == DrawerSizing.cardChrome + (32 + 36) + 32 + 10)
        #expect(DrawerSizing.quotaCard(bars: 2) == DrawerSizing.cardChrome + 2 * 23 + 10)
    }

    @Test func sessionsFittingTruncatesWithRoomForMoreLine() {
        let counts = [0, 0, 0, 0, 0, 0]
        let all = DrawerSizing.agentsCard(subagentCounts: counts)
        #expect(DrawerSizing.sessionsFitting(subagentCounts: counts, maxHeight: all) == 6)
        let n = DrawerSizing.sessionsFitting(subagentCounts: counts, maxHeight: all - 1)
        #expect(n < 6 && n >= 1)
        #expect(DrawerSizing.agentsCard(subagentCounts: Array(counts.prefix(n)), hidden: 6 - n) <= all - 1)
        #expect(DrawerSizing.sessionsFitting(subagentCounts: counts, maxHeight: 10) == 1)
        #expect(DrawerSizing.sessionsFitting(subagentCounts: [], maxHeight: 100) == 0)
    }
}
