import Foundation
import PhareCore
import Testing

@testable import LighthouseCore

@Suite("Mails envoyés : bandeau de Courrier")
struct SentMailTests {
    static let json = """
        {"version":1,"envoyes":{
          "cochees":[{"id":"e3","titre":"📧 Envoyer le plan","destinataire":"Camille Exemple",
            "coche_le":"2030-03-12T09:00:00+01:00","lien_mail":"message://c"}],
          "a_confirmer":[{"id":"e1","id_tache":"T1","titre":"📧 Rendre le devis","destinataire":"Alex Exemple",
            "envoye_le":"2030-03-11T18:00:00+01:00","lien_mail":"message://a"}],
          "relances":[{"id":"e2","destinataire":"Sam Exemple","objet":"Salle","demande":"Confirmer la salle",
            "envoye_le":"2030-03-05T10:00:00+01:00","jours":5,"lien_mail":"message://b"}]}}
        """

    func decoded() throws -> LHSnapshot { try LHSnapshot.decode(Data(Self.json.utf8)) }

    func ctx(
        _ s: LHSnapshot?, capable: Bool = true, expanded: Bool = false, privacy: LHPrivacy = .open,
        busy: Set<String> = [], index: Int = 0
    ) -> LHPlan.Context {
        .init(
            snapshot: s, status: .live, privacy: privacy, now: Clock.now, calendar: Clock.calendar,
            locale: Clock.locale, sent: capable, expandedSent: expanded, busySent: busy, sentIndex: index)
    }

    func banner(_ c: LHPlan.Context) -> LHSentCard? {
        for card in LHPlan.mail(c) { if case .sent(let s) = card.kind { return s } }
        return nil
    }

    @Test func decodesTheThreeLists() throws {
        let sent = try decoded().sent
        #expect(sent.count == 3 && sent.toConfirm[0].taskID == "T1" && sent.followUps[0].days == 5)
        #expect(sent.ticked[0].tickedAt != nil && sent.toConfirm[0].mailLink == "message://a")
    }

    @Test func missingKeyOrListMeansEmpty() throws {
        #expect(try LHSnapshot.decode(Data(#"{"version":1}"#.utf8)).sent == LHSent())
        let partial = try LHSnapshot.decode(Data(#"{"envoyes":{"relances":[{"id":"r"}]}}"#.utf8)).sent
        #expect(partial.count == 1 && partial.followUps[0].id == "r")
    }

    @Test func absentWithoutCapabilityOrItems() throws {
        #expect(banner(ctx(try decoded(), capable: false)) == nil)
        #expect(banner(ctx(try LHSnapshot.decode(Data(#"{"version":1}"#.utf8)))) == nil)
    }

    @Test func titlesAndSingulars() {
        func title(_ c: Int, _ r: Int, _ t: Int) -> String {
            LHPlan.sentTitle(
                LHSent(
                    ticked: Array(repeating: .init(), count: t), toConfirm: Array(repeating: .init(), count: c),
                    followUps: Array(repeating: .init(), count: r)))
        }
        #expect(title(2, 1, 3) == "2 à confirmer · 1 relance")
        #expect(title(1, 0, 0) == "1 à confirmer")
        #expect(title(0, 2, 1) == "2 relances")
        #expect(title(0, 0, 3) == "3 tâches cochées")
        #expect(title(0, 0, 1) == "1 tâche cochée")
    }

    @Test func orderTextsAndButtons() throws {
        let s = try decoded()
        let items = (0..<3).compactMap { banner(ctx(s, expanded: true, index: $0))?.item }
        #expect(items.map(\.id) == ["e1", "e2", "e3"])
        #expect(items.map(\.label) == ["Fait ?", "Sans réponse", "Cochée par votre mail"])
        #expect(items[0].lines == ["Rendre le devis", "Mail envoyé à Alex Exemple, hier"] && items[0].age == nil)
        #expect(items[1].lines == ["Sam Exemple", "Confirmer la salle"] && items[1].age == "depuis 5 jours")
        #expect(items[2].lines == ["Envoyer le plan", "Camille Exemple"] && items[2].age == "aujourd'hui")
        #expect(items[0].actions.map(\.label) == ["C'est fait", "Pas encore"])
        #expect(items[1].actions.map(\.label) == ["Créer la tâche", "Pas la peine"])
        #expect(items[2].actions.map(\.label) == ["Rouvrir"])
        #expect(items.map(\.quiet) == [false, false, true])
    }

    @Test func subjectReplacesAMissingRequest() throws {
        var s = try decoded()
        s.sent.followUps[0].request = ""
        #expect(banner(ctx(s, expanded: true, index: 1))?.item?.lines == ["Sam Exemple", "Salle"])
    }

    @Test func indexIsBoundedAndBusyFlagged() throws {
        let s = try decoded()
        #expect(banner(ctx(s, expanded: true, index: -3))?.position == "1/3")
        let last = banner(ctx(s, expanded: true, index: 9))
        #expect(last?.position == "3/3" && last?.hasNext == false && last?.hasPrevious == true)
        #expect(banner(ctx(s, expanded: true, busy: ["e1"]))?.item?.busy == true)
        #expect(banner(ctx(s))?.item == nil)
    }

    @Test func discreetShowsNeitherTextNorLink() throws {
        let s = try decoded()
        for reason in [LHMaskReason.discreetMode, .screenSharing] {
            let items = (0..<3).compactMap {
                banner(ctx(s, expanded: true, privacy: LHPrivacy(maskReason: reason), index: $0))?.item
            }
            #expect(items.allSatisfy { $0.lines.isEmpty && $0.mailLink == nil && !$0.actions.isEmpty })
            #expect(items.map(\.age) == ["hier", "depuis 5 jours", "aujourd'hui"])
        }
    }

    @Test func fiveGestureBodies() throws {
        let s = try decoded()
        let requests = (0..<3).flatMap { banner(ctx(s, expanded: true, index: $0))!.item!.actions.map(\.request) }
        let bodies = try requests.map { r -> NSDictionary in
            let data = try #require(r.body())
            return try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
        }
        #expect(
            bodies == [
                ["geste": "envoi_fait", "id_envoi": "e1"], ["geste": "envoi_pas_fait", "id_envoi": "e1"],
                ["geste": "relance_creer", "id_envoi": "e2"], ["geste": "relance_inutile", "id_envoi": "e2"],
                ["geste": "envoi_rouvrir", "id_envoi": "e3"],
            ] as [NSDictionary])
    }

    @Test func onlyOneBannerOpen() {
        #expect(LHMailBanner.toggled(nil, tap: .sent) == .sent)
        #expect(LHMailBanner.toggled(.duplicates, tap: .sent) == .sent)
        #expect(LHMailBanner.toggled(.sent, tap: .duplicates) == .duplicates)
        #expect(LHMailBanner.toggled(.sent, tap: .sent) == nil)
    }

    @Test func heightIsFixed() throws {
        let s = try decoded()
        let heights = (0..<3).compactMap { banner(ctx(s, expanded: true, index: $0))?.contentHeight }
        let masked = banner(ctx(s, expanded: true, privacy: LHPrivacy(maskReason: .discreetMode)))?.contentHeight
        #expect(LHSizing.sentItemHeight == 92)
        #expect(heights == [120, 120, 120] && masked == 120)
        #expect(banner(ctx(s))?.contentHeight == 22)
    }

    /// Deux bandeaux, message de geste et tâches : la page tient dans la hauteur donnée, et les bandeaux rendent
    /// exactement leur place à la liste des tâches.
    @Test func pageNeverExceedsItsHeight() throws {
        var s = try decoded()
        s.mail.tasks = (0..<30).map { LHMailTask(id: "t\($0)", title: "📧 Tâche \($0)", isSensitive: false) }
        let group = LHDuplicateGroup(id: "g", absorbed: [.init(), .init(), .init(), .init()])
        for height in stride(from: CGFloat(680), through: 1100, by: 7) {
            for duplicates in [false, true] {
                for hasSent in [false, true] {
                    for open in [nil, LHMailBanner.duplicates, .sent] {
                        for feedback in [nil, LHFeedback(message: "Fait.", undoID: "x")] {
                            var snapshot = s
                            snapshot.duplicates = duplicates ? [group] : []
                            var c = ctx(snapshot, capable: hasSent, expanded: open == .sent)
                            c.duplicates = true
                            c.expandedDuplicates = open == .duplicates
                            c.feedback = feedback
                            c.availableHeight = height
                            let cards = LHPlan.mail(c)
                            let rows = DrawerLayout.rows(
                                of: cards.enumerated().map {
                                    .init(id: $0.offset, size: $0.element.size, height: $0.element.height)
                                })
                            #expect(DrawerLayout.height(of: rows) <= height)
                        }
                    }
                }
            }
        }
    }
}
