import Foundation
import Testing

@testable import LighthouseCore

@Suite("Contrat v1 : décodage tolérant")
struct ContractTests {
    @Test func decodesTheTiroirFixture() throws {
        let s = try Fixture.snapshot()
        #expect(s.version == 1)
        #expect(!s.isFromNewerContract)
        #expect(s.today.next?.title == "Cours d'exemple")
        #expect(s.today.next?.place == "Salle B")
        #expect(s.today.next?.travelMinutes == 20)
        #expect(s.today.next?.hasSheet == false)
        #expect(s.today.next?.leaveAt == Clock.date("2030-03-12T16:05:00+01:00"))
        #expect(s.today.following.count == 1)
        #expect(s.today.freeMinutes == 150)
        #expect(s.today.dueCount == 2)
        #expect(s.today.lateCount == 1)
        #expect(s.dues.count == 4)  // dont une échéance d'école (J0.48)
        #expect(s.dues.filter(\.isSchool).count == 1)
        #expect(s.dues[0].hasTime && s.dues[0].hasNoSlot)
        #expect(s.dues[1].isLate)
        #expect(s.validities == [LHValidity(name: "Validité d'exemple", days: 24)])
        #expect(s.mail.urgent24h == 1 && s.mail.important24h == 4)
        #expect(s.mail.tasks.count == 1 && s.mail.tasks[0].isSensitive)
        #expect(s.freshness.agenda == Clock.date("2030-03-12T15:55:00+01:00"))
        #expect(s.freshness.mail == Clock.date("2030-03-12T15:40:00+01:00"))
    }

    @Test func decodesTheEtatFixture() throws {
        let e = try LHServerState.decode(Fixture.data("etat"))
        #expect(e.version == 1)
        #expect(e.servedVersions == [1])
        #expect(e.pages == ["calendrier", "a_caser", "echeances", "courrier"])
        #expect(e.supports("gestes") && e.supports("usage") && !e.supports("autre"))
        #expect(e.servesSupportedVersion)
        #expect(e.serves(page: "courrier"))
        #expect(!e.serves(page: "inconnue"))
    }

    @Test func missingFieldsTakeDefaults() throws {
        let s = try LHSnapshot.decode(Data("{}".utf8))
        #expect(s == LHSnapshot())
        #expect(s.today.next == nil && s.dues.isEmpty && s.mail.tasks.isEmpty)
        let e = try LHServerState.decode(Data("{}".utf8))
        #expect(e.servesSupportedVersion && e.serves(page: "n'importe"))
    }

    @Test func unknownFieldsAreIgnored() throws {
        let json = """
            {"version": 1, "nouveau": {"a": 1}, "aujourdhui": {"dues": 3, "futur": [1, 2]},
             "courrier": {"urgents_24h": 2, "extra": true}}
            """
        let s = try LHSnapshot.decode(Data(json.utf8))
        #expect(s.today.dueCount == 3)
        #expect(s.mail.urgent24h == 2)
    }

    @Test func wrongTypesFallBackAndBadElementsAreDropped() throws {
        let json = """
            {"aujourdhui": {"dues": "beaucoup", "prochain": 12, "temps_libre_min": null},
             "echeances": [{"id_tache": "A", "titre": "Bon"}, 7, {"id_tache": "B", "titre": ["x"], "echeance": "pas une date"}],
             "validites": "rien"}
            """
        let s = try LHSnapshot.decode(Data(json.utf8))
        #expect(s.today.dueCount == 0)
        #expect(s.today.next == nil)
        #expect(s.today.freeMinutes == nil)
        #expect(s.dues.map(\.id) == ["A", "B"])
        #expect(s.dues[1].title == "" && s.dues[1].due == nil)
        #expect(s.validities.isEmpty)
    }

    @Test func aFutureVersionIsFlaggedButRead() throws {
        let s = try LHSnapshot.decode(Data(#"{"version": 2, "aujourdhui": {"dues": 5}}"#.utf8))
        #expect(s.isFromNewerContract)
        #expect(s.today.dueCount == 5)
    }

    @Test func aTaskWithoutSensitiveFlagIsTreatedAsSensitive() throws {
        let s = try LHSnapshot.decode(Data(#"{"courrier": {"taches": [{"id_tache": "T", "titre": "x"}]}}"#.utf8))
        #expect(s.mail.tasks[0].isSensitive)
    }

    @Test func nonObjectFails() {
        #expect(throws: (any Error).self) { try LHSnapshot.decode(Data("[1, 2]".utf8)) }
        #expect(throws: (any Error).self) { try LHSnapshot.decode(Data("pas du json".utf8)) }
    }

    @Test func shiftingMovesEveryDateTogether() throws {
        let s = try Fixture.snapshot()
        let moved = s.shifted(by: 3600)
        #expect(moved.generatedAt == s.generatedAt?.addingTimeInterval(3600))
        #expect(moved.today.next?.start == s.today.next?.start?.addingTimeInterval(3600))
        #expect(moved.today.next?.leaveAt == s.today.next?.leaveAt?.addingTimeInterval(3600))
        #expect(moved.dues[0].due == s.dues[0].due?.addingTimeInterval(3600))
        #expect(moved.mail.tasks[0].due == s.mail.tasks[0].due?.addingTimeInterval(3600))
        #expect(moved.today.dueCount == s.today.dueCount && moved.mail.tasks[0].title == s.mail.tasks[0].title)
    }

    @Test func parsesDatesWithAndWithoutFractions() {
        #expect(ISODate.parse("2030-03-12T16:02:00+01:00") == ISODate.parse("2030-03-12T15:02:00Z"))
        #expect(ISODate.parse("2030-03-12T16:02:00.250+01:00") != nil)
        #expect(ISODate.parse("hier") == nil)
    }
}
