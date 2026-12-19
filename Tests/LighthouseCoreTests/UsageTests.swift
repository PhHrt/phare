import Foundation
import Testing

@testable import LighthouseCore

@Suite("Usage du tiroir signalé à Portal")
struct UsageTests {
    private func json(_ data: Data?) throws -> [String: String] {
        let data = try #require(data)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    @Test func encodesOpeningAndPage() throws {
        #expect(try json(LHUsageEvent.opened.body()) == ["evenement": "ouverture"])
        #expect(try json(LHUsageEvent.page("courrier").body()) == ["evenement": "page", "page": "courrier"])
    }

    @Test func unknownPageSendsNothing() {
        #expect(LHUsageEvent.pageShown("secret") == nil)
        #expect(LHUsageEvent.page("secret").body() == nil)
        for id in ["overview", "calendrier", "a_caser", "echeances", "courrier", "agents", "library"] {
            #expect(LHUsageEvent.pageShown(id) == .page(id))
        }
    }

    @Test func sendsOnlyWhenPairedAndAnnounced() throws {
        let with = try LHServerState.decode(Fixture.data("etat"))
        #expect(LHUsageEvent.decide(server: with, paired: true) == .send)
        #expect(LHUsageEvent.decide(server: with, paired: false) == .drop)
        let old = LHServerState(version: 1, servedVersions: [1], pages: [], capabilities: ["lire", "gestes"])
        #expect(LHUsageEvent.decide(server: old, paired: true) == .drop)
    }

    /// Première ouverture après le lancement : l'état de Portal n'est pas encore là, l'événement attend.
    @Test func waitsForPortalStateBeforeDeciding() {
        #expect(LHUsageEvent.decide(server: nil, paired: true) == .hold)
        #expect(LHUsageEvent.decide(server: nil, paired: false) == .drop)
    }
}
