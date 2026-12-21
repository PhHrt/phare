import Foundation
import Testing

@testable import LighthouseCore

@Suite("Doublons : bandeau en tête de Courrier")
struct DuplicatesTests {
    func ctx(
        _ s: LHSnapshot?, capable: Bool = true, expanded: Bool = false, privacy: LHPrivacy = .open,
        busy: Set<String> = []
    ) -> LHPlan.Context {
        .init(
            snapshot: s, status: .live, privacy: privacy, now: Clock.now, calendar: Clock.calendar,
            locale: Clock.locale, duplicates: capable, expandedDuplicates: expanded, busyDuplicates: busy)
    }

    func banner(_ cards: [LHCard]) -> LHDuplicatesCard? {
        for c in cards { if case .duplicates(let d) = c.kind { return d } }
        return nil
    }

    func group(_ id: String, absorbed: Int, sure: Bool = true, source: String = "Service d'exemple") -> LHDuplicateGroup
    {
        LHDuplicateGroup(
            id: id, isSure: sure, reason: sure ? "Même fil" : "Même expéditeur", source: source,
            keep: LHDuplicateTask(id: "K", title: "📧 Garder · \(source)"),
            absorbed: (0..<absorbed).map { LHDuplicateTask(id: "A\($0)", title: "📧 Absorbée \($0) · \(source)") })
    }

    func snap(_ groups: [LHDuplicateGroup]) throws -> LHSnapshot {
        var s = try Fixture.snapshot()
        s.duplicates = groups
        return s
    }

    @Test func fixtureDecodesBothGroups() throws {
        let s = try Fixture.snapshot()
        #expect(s.duplicates.count == 2)
        #expect(s.duplicates[0].isSure && s.duplicates[0].source == "Service d'exemple")
        #expect(s.duplicates[0].absorbed.count == 1 && s.duplicates[0].keep.id == "T-EXEMPLE-9")
        #expect(!s.duplicates[1].isSure && s.duplicates[1].source.isEmpty && s.duplicates[1].absorbed.count == 2)
        #expect(try LHServerState.decode(Fixture.data("etat")).supports("doublons"))
    }

    @Test func missingKeyMeansNoGroups() throws {
        let s = try LHSnapshot.decode(Data(#"{"version":1}"#.utf8))
        #expect(s.duplicates.isEmpty)
    }

    @Test func titleIsSingularOrPlural() throws {
        let one = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 1)]))))
        #expect(one?.title == "1 groupe à regrouper")
        let two = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 1), group("b", absorbed: 1)]))))
        #expect(two?.title == "2 groupes à regrouper")
    }

    @Test func bannerIsFirstAndCollapsedByDefault() throws {
        let cards = LHPlan.mail(ctx(try snap([group("a", absorbed: 1)])))
        guard case .duplicates(let d) = cards.first?.kind else {
            Issue.record("pas en tête")
            return
        }
        #expect(!d.expanded)
        let open = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 1)]), expanded: true)))
        #expect(open?.expanded == true)
        #expect(open!.contentHeight > d.contentHeight)
    }

    @Test func absentWithoutCapabilityOrGroups() throws {
        #expect(banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 1)]), capable: false))) == nil)
        #expect(banner(LHPlan.mail(ctx(try snap([])))) == nil)
    }

    @Test func titlesAreCutAtThree() throws {
        let g = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 5)]), expanded: true)))?.groups[0]
        #expect(g?.absorbed.count == 3 && g?.more == "… 2 autres" && g?.count == "6 tâches")
        #expect(g?.keep == "Garder · Service d'exemple (gardée)")
        let exact = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 3)]), expanded: true)))?.groups[0]
        #expect(exact?.absorbed.count == 3 && exact?.more == nil)
    }

    @Test func labelFollowsCertainty() throws {
        let d = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 1), group("b", absorbed: 1, sure: false)]))))
        #expect(d?.groups.map(\.label) == ["Même fil", "À vérifier"])
    }

    @Test func discreetKeepsBannerWithoutTitles() throws {
        let s = try snap([group("a", absorbed: 4)])
        for reason in [LHMaskReason.discreetMode, .screenSharing] {
            let g = banner(LHPlan.mail(ctx(s, expanded: true, privacy: LHPrivacy(maskReason: reason))))?.groups[0]
            #expect(g != nil && g?.keep == nil && g?.absorbed.isEmpty == true && g?.more == nil && g?.source == nil)
            #expect(g?.label == "Même fil" && g?.count == "5 tâches")
        }
    }

    @Test func busyGroupIsFlagged() throws {
        let d = banner(LHPlan.mail(ctx(try snap([group("a", absorbed: 1), group("b", absorbed: 1)]), busy: ["b"])))
        #expect(d?.groups.map(\.busy) == [false, true])
    }

    @Test func gestureBodiesAndReply() throws {
        func body(_ r: LHGestureRequest) throws -> NSDictionary {
            let data = try #require(r.body())
            return try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
        }
        #expect(try body(.regroup(groupID: "dbl:1")) == ["geste": "regrouper", "id_groupe": "dbl:1"] as NSDictionary)
        #expect(
            try body(.notDuplicate(groupID: "dbl:1")) == ["geste": "pas_doublon", "id_groupe": "dbl:1"] as NSDictionary)
        let ok = #"{"ok":true,"message":"Regroupé.","annulable":true,"annuler":{"id_action":"tache:X"}}"#
        #expect(
            LHGestureResult.parse(status: 200, data: Data(ok.utf8))
                == .done(LHGestureReply(message: "Regroupé.", isUndoable: true, undoID: "tache:X")))
        let ko = #"{"ok":false,"annulable":false,"message":"Portal n'a pas pu regrouper."}"#
        #expect(
            LHGestureResult.parse(status: 200, data: Data(ko.utf8))
                == .done(LHGestureReply(message: "Portal n'a pas pu regrouper.", isUndoable: false, isOK: false)))
    }
}
