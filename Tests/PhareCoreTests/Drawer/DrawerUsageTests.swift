import Foundation
import Testing

@testable import PhareCore

@Suite("Usage du tiroir : ouvertures et pages vues")
struct DrawerUsageTests {
    private let t0 = Date(timeIntervalSince1970: 1000)
    private func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

    @Test func openEmitsOnceAndOpeningPageCountsAfterOneSecond() {
        var tracker = DrawerUsageTracker()
        #expect(tracker.open(page: .overview, now: t0) == .opened)
        #expect(tracker.due(now: at(0.5)) == nil)
        #expect(tracker.due(now: at(1)) == .pageShown(.overview))
        #expect(tracker.due(now: at(5)) == nil)
    }

    @Test func pageLeftBeforeOneSecondDoesNotCount() {
        var tracker = DrawerUsageTracker()
        _ = tracker.open(page: .overview, now: t0)
        tracker.show(page: .agents, now: at(0.6))
        #expect(tracker.due(now: at(1.2)) == nil)
        #expect(tracker.due(now: at(1.6)) == .pageShown(.agents))
    }

    @Test func returningToAPageCountsAgain() {
        var tracker = DrawerUsageTracker()
        _ = tracker.open(page: .overview, now: t0)
        #expect(tracker.due(now: at(1)) == .pageShown(.overview))
        tracker.show(page: .agents, now: at(2))
        #expect(tracker.due(now: at(3)) == .pageShown(.agents))
        tracker.show(page: .overview, now: at(4))
        #expect(tracker.due(now: at(5)) == .pageShown(.overview))
    }

    @Test func sameSectionDoesNotRestartTheClock() {
        var tracker = DrawerUsageTracker()
        _ = tracker.open(page: .library, now: t0)
        tracker.show(page: .library, now: at(0.9))
        #expect(tracker.due(now: at(1)) == .pageShown(.library))
    }

    @Test func closingCancelsPendingCount() {
        var tracker = DrawerUsageTracker()
        _ = tracker.open(page: .overview, now: t0)
        tracker.close()
        #expect(tracker.due(now: at(3)) == nil)
        #expect(tracker.delayUntilDue(now: at(3)) == nil)
        // Une nouvelle ouverture recompte.
        #expect(tracker.open(page: .overview, now: at(10)) == .opened)
        #expect(tracker.due(now: at(11)) == .pageShown(.overview))
    }

    @Test func suspensionPausesAndRestarts() {
        var tracker = DrawerUsageTracker()
        _ = tracker.open(page: .overview, now: t0)
        tracker.setSuspended(true, now: at(0.5))
        #expect(tracker.due(now: at(5)) == nil)
        tracker.setSuspended(false, now: at(6))
        #expect(tracker.due(now: at(6.5)) == nil)
        #expect(tracker.due(now: at(7)) == .pageShown(.overview))
    }

    @Test func delayReflectsRemainingTime() {
        var tracker = DrawerUsageTracker()
        _ = tracker.open(page: .overview, now: t0)
        #expect(tracker.delayUntilDue(now: at(0.25)) == 0.75)
    }
}
