import Foundation
import PhareCore
import Testing

@testable import LighthouseCore

@Suite("Échéances d'école et second fuseau")
struct SchoolAndZoneTests {
    func ctx(_ s: LHSnapshot?, privacy: LHPrivacy = .open, now: Date = Clock.now) -> LHPlan.Context {
        .init(
            snapshot: s, status: .live, privacy: privacy, now: now, availableHeight: 700, calendar: Clock.calendar,
            locale: Clock.locale)
    }

    func snapshot(_ json: String) throws -> LHSnapshot { try LHSnapshot.decode(Data(json.utf8)) }

    static let mixed = """
        {"version":1,"echeances":[
          {"id_tache":"t1","titre":"Rendre le devoir","liste":"🎓 HEC","echeance":"2030-03-14T09:00:00+01:00","heure":true},
          {"id_tache":"","titre":"Dépôt du mémoire","liste":"","echeance":"2030-03-13T00:00:00+01:00","heure":false,
           "en_retard":false,"sensible":false,"sans_creneau":false,"lien_mail":"message://%3Cabc%40example.test%3E",
           "origine":"ecole"},
          {"id_tache":"t2","titre":"Sans origine","liste":"","echeance":"2030-03-15T09:00:00+01:00","heure":true,
           "origine":"inconnue"}]}
        """

    func rows(_ cards: [LHCard]) -> [LHRow] {
        guard case .list(let items)? = cards.first?.kind else { return [] }
        return items.compactMap { if case .row(let r) = $0 { r } else { nil } }
    }

    // MARK: Décodage

    @Test func originDefaultsToTask() throws {
        let s = try snapshot(Self.mixed)
        #expect(s.dues.map(\.origin) == [.task, .school, .task])
        #expect(s.dues[1].isSchool && s.dues[1].mailLink == "message://%3Cabc%40example.test%3E")
        #expect(try snapshot(#"{"echeances":[{"titre":"x"}]}"#).dues.first?.origin == .task)
    }

    @Test func secondZoneDecodes() throws {
        let with = try snapshot(
            #"{"calendrier":{"elements":[],"second_fuseau":{"zone":"Europe/Zone","nom":"Ville","decalage_min":-420}}}"#)
        #expect(with.calendar?.secondZone == LHSecondZone(zone: "Europe/Zone", name: "Ville", offsetMinutes: -420))
        #expect(try snapshot(#"{"calendrier":{"elements":[],"second_fuseau":null}}"#).calendar?.secondZone == nil)
        #expect(try snapshot(#"{"calendrier":{"elements":[]}}"#).calendar?.secondZone == nil)
        #expect(try snapshot(#"{"calendrier":{"elements":[],"second_fuseau":"x"}}"#).calendar?.secondZone == nil)
        #expect(try snapshot(#"{"etat":1}"#).calendar == nil)
        let caps = try LHServerState.decode(Data(#"{"capacites":["lire","second_fuseau"]}"#.utf8))
        #expect(caps.supports("second_fuseau"))
    }

    // MARK: Page Échéances

    @Test func schoolRowIsSortedWithTasksAndHasNoTaskActions() throws {
        let r = rows(LHPlan.dues(ctx(try snapshot(Self.mixed))))
        #expect(r.map(\.title) == ["🎓 Dépôt du mémoire", "Rendre le devoir", "Sans origine"])
        let school = r[0]
        #expect(school.isSchool && school.task == nil)
        #expect(school.openLink == "message://%3Cabc%40example.test%3E")
        #expect(LHItemOpening.mailURL(school.openLink)?.scheme == "message")
        #expect(r[1].task?.actionable == true && r[1].isSchool == false)
    }

    @Test func schoolRowStaysVisibleButDoesNotOpenMailWhileMasked() throws {
        let s = try snapshot(Self.mixed)
        let r = rows(LHPlan.dues(ctx(s, privacy: LHPrivacy(maskReason: .discreetMode))))
        #expect(r[0].title == "🎓 Dépôt du mémoire" && r[0].openLink == nil)
    }

    @Test func schoolLinkWithOtherSchemeIsNotOpenable() throws {
        let s = try snapshot(
            #"{"echeances":[{"titre":"X","echeance":"2030-03-13T00:00:00+01:00","lien_mail":"https://example.test","origine":"ecole"}]}"#
        )
        #expect(rows(LHPlan.dues(ctx(s))).first?.openLink == nil)
    }

    @Test func pastSchoolDeadlineIsNotLate() throws {
        let s = try snapshot(
            #"{"echeances":[{"titre":"Passé","echeance":"2030-03-10T00:00:00+01:00","origine":"ecole"}]}"#)
        #expect(rows(LHPlan.dues(ctx(s))).isEmpty)
    }

    // MARK: Second fuseau

    func zone(_ name: String = "Paris", _ id: String = "Europe/Paris", _ off: Int? = nil) -> LHSecondZone {
        LHSecondZone(zone: id, name: name, offsetMinutes: off)
    }

    let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    @Test func headerInWinterAndSummer() {
        // 2030-01-15 15:12 à Tokyo = 07:12 à Paris (hiver, −8 h).
        let winter = Clock.date("2030-01-15T15:12:00+09:00")
        #expect(zone().headerText(now: winter, local: tokyo) == "Paris 07:12 (−8 h)")
        // En été, Paris avance d'une heure : 2030-07-15 15:12 à Tokyo = 08:12 à Paris (−7 h).
        let summer = Clock.date("2030-07-15T15:12:00+09:00")
        #expect(zone().headerText(now: summer, local: tokyo) == "Paris 08:12 (−7 h)")
    }

    @Test func headerPositiveAndHalfHour() {
        let now = Clock.date("2030-01-15T12:00:00+01:00")
        let india = LHSecondZone(zone: "Asia/Kolkata", name: "Delhi")
        let paris = TimeZone(identifier: "Europe/Paris")!
        #expect(india.headerText(now: now, local: paris) == "Delhi 16:30 (+4 h 30)")
        let newfoundland = LHSecondZone(zone: "America/St_Johns", name: "Terre-Neuve")
        #expect(newfoundland.headerText(now: now, local: paris) == "Terre-Neuve 07:30 (−4 h 30)")
    }

    @Test func providedOffsetWinsAndInvalidZoneIsHidden() {
        let now = Clock.date("2030-01-15T15:12:00+09:00")
        #expect(zone("Paris", "Europe/Paris", -300).headerText(now: now, local: tokyo) == "Paris 07:12 (−5 h)")
        #expect(zone("X", "Nulle/Part").headerText(now: now, local: tokyo) == nil)
        #expect(zone("X", "").headerText(now: now, local: tokyo) == nil)
    }

    @Test func calendarHeaderShowsZoneAndSeen() throws {
        let json =
            #"{"calendrier":{"elements":[],"second_fuseau":{"zone":"Europe/Paris","nom":"Paris","decalage_min":-420}}}"#
        let s = try snapshot(json)
        var c = ctx(s, now: Clock.date("2030-01-15T15:12:00+09:00"))
        var cal = Clock.calendar
        cal.timeZone = tokyo
        c.calendar = cal
        // heure lue dans la zone, écart fourni par Portal
        #expect(LHPlan.calendar(c).first?.seen == "Paris 07:12 (−7 h)")
        let none = try snapshot(#"{"calendrier":{"elements":[],"second_fuseau":null}}"#)
        var c2 = ctx(none)
        c2.calendar = cal
        #expect(LHPlan.calendar(c2).first?.seen == nil)
    }
}
