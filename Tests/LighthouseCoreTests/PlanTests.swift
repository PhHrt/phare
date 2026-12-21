import Foundation
import PhareCore
import Testing

@testable import LighthouseCore

@Suite("Format, fraîcheur et choix des cartes")
struct PlanTests {
    func ctx(
        _ snapshot: LHSnapshot?, status: FeedStatus = .live, privacy: LHPrivacy = .open, now: Date = Clock.now,
        height: CGFloat = 700
    ) -> LHPlan.Context {
        .init(
            snapshot: snapshot, status: status, privacy: privacy, now: now, availableHeight: height,
            calendar: Clock.calendar, locale: Clock.locale)
    }

    // MARK: Format

    @Test func durationsAndCountdowns() {
        #expect(LHFormat.duration(minutes: 150) == "2 h 30")
        #expect(LHFormat.duration(minutes: 120) == "2 h")
        #expect(LHFormat.duration(minutes: 45) == "45 min")
        var e = LHEvent(start: Clock.now.addingTimeInterval(25 * 60), end: Clock.now.addingTimeInterval(85 * 60))
        #expect(LHFormat.untilStart(e, now: Clock.now) == "dans 25 min")
        e.start = Clock.now.addingTimeInterval(-60)
        #expect(LHFormat.untilStart(e, now: Clock.now) == "en cours")
        e.end = Clock.now.addingTimeInterval(-1)
        #expect(LHFormat.untilStart(e, now: Clock.now) == "terminé")
    }

    @Test func leaveLine() {
        let start = Clock.date("2030-03-12T16:30:00+01:00")
        var e = LHEvent(start: start, leaveAt: Clock.date("2030-03-12T16:15:00+01:00"), travelMinutes: 20)
        let early = LHFormat.leave(e, now: Clock.now, calendar: Clock.calendar)
        #expect(early?.text == "Pars à 16:15 · 20 min" && early?.late == false)
        let late = LHFormat.leave(e, now: Clock.date("2030-03-12T16:20:00+01:00"), calendar: Clock.calendar)
        #expect(late?.text == "Pars maintenant · 20 min" && late?.late == true)
        e.leaveAt = nil
        #expect(LHFormat.leave(e, now: Clock.now, calendar: Clock.calendar) == nil)
    }

    @Test func dayLabels() {
        let now = Clock.now
        func label(_ d: String) -> String {
            LHFormat.dayLabel(Clock.date(d), now: now, calendar: Clock.calendar, locale: Clock.locale)
        }
        #expect(label("2030-03-12T20:00:00+01:00") == "Aujourd'hui")
        #expect(label("2030-03-13T09:00:00+01:00") == "Demain")
        #expect(label("2030-03-14T09:00:00+01:00") == "Jeudi 14")
    }

    // MARK: Fraîcheur

    @Test func ageAndStaleAgenda() throws {
        #expect(Freshness.age(of: Clock.now, now: Clock.now.addingTimeInterval(20)) == "à l'instant")
        #expect(Freshness.age(of: Clock.now, now: Clock.now.addingTimeInterval(12 * 60)) == "il y a 12 min")
        #expect(Freshness.age(of: Clock.now, now: Clock.now.addingTimeInterval(3 * 3600)) == "il y a 3 h")
        #expect(Freshness.age(of: Clock.now, now: Clock.now.addingTimeInterval(50 * 3600)) == "il y a 2 j")
        let s = try Fixture.snapshot()  // agenda vérifié à 15:55
        #expect(!Freshness.isAgendaStale(s, now: Clock.date("2030-03-12T16:20:00+01:00")))
        #expect(Freshness.isAgendaStale(s, now: Clock.date("2030-03-12T16:30:00+01:00")))
        #expect(
            Freshness.agendaNote(s, now: Clock.date("2030-03-12T16:30:00+01:00"), calendar: Clock.calendar)
                == "agenda vérifié à 15:55")
        #expect(Freshness.agendaNote(s, now: Clock.now, calendar: Clock.calendar) == nil)
        #expect(Freshness.seenAt(Clock.now, calendar: Clock.calendar) == "vu à 16:07")
    }

    // MARK: États

    @Test func statesWithoutPhoto() {
        func title(_ status: FeedStatus) -> String? {
            guard case .message(let t, _)? = LHPlan.calendar(ctx(nil, status: status)).first?.kind else { return nil }
            return t
        }
        #expect(title(.notPaired) == "Pas encore appairé")
        #expect(title(.unauthorized) == "Appairage à refaire")
        #expect(title(.unreachable) == "Portal injoignable")
        #expect(title(.incompatible) == "Version non prise en charge")
        #expect(LHPlan.calendar(ctx(nil, status: .loading)).first?.kind == .text("Lecture de Portal…"))
        #expect(LHPlan.dues(ctx(nil)).isEmpty && LHPlan.mail(ctx(nil)).isEmpty)
    }

    @Test func offlineDatesEveryCardAndAddsTheNote() throws {
        let cards = LHPlan.calendar(
            ctx(try Fixture.snapshot(), status: .offline(lastSeen: Clock.date("2030-03-12T15:40:00+01:00"))))
        #expect(cards.filter { $0.seen != nil }.allSatisfy { $0.seen?.hasSuffix("vu à 15:40") == true })
        #expect(cards.first?.seen?.hasSuffix("vu à 15:40") == true)  // précédé du second fuseau de la fixture
        #expect(cards.last?.kind == .note("Le cerveau ne répond pas · Phare continue seul"))
    }

    @Test func staleAgendaAndNewerContractAddNotes() throws {
        var s = try Fixture.snapshot()
        s.version = 2
        let cards = LHPlan.calendar(ctx(s, now: Clock.date("2030-03-12T16:40:00+01:00")))
        let notes = cards.compactMap { c -> String? in if case .note(let t) = c.kind { t } else { nil } }
        #expect(notes == ["agenda vérifié à 15:55", "Contrat de Portal plus récent : détails manquants"])
    }

    // MARK: Échéances

    @Test func duesAreGroupedWithLateFirst() throws {
        let cards = LHPlan.dues(ctx(try Fixture.snapshot()))
        guard case .list(let items) = cards[0].kind else {
            Issue.record("pas de liste")
            return
        }
        #expect(cards[0].label == "14 prochains jours")
        #expect(items[0] == .header("En retard", tone: .late))
        guard case .row(let late) = items[1] else {
            Issue.record("pas de ligne en retard")
            return
        }
        #expect(late.title == "Rendre le dossier d'exemple" && late.timeTone == .late && late.time == "lun.")
        #expect(late.list == "Projets")
        #expect(items[2] == .header("Demain", tone: .normal))
        guard case .row(let tomorrow) = items[3] else {
            Issue.record("pas de ligne de demain")
            return
        }
        #expect(tomorrow.time == "09:00" && tomorrow.title == "Quiz d'exemple")
        // Validités : celle de la fixture expire dans 24 jours.
        #expect(cards[1].label == "Validités")
        #expect(cards[0].height == DrawerSizing.cardChrome + LHSizing.listHeight(items))
    }

    func lateSnapshot() -> LHSnapshot {
        var s = LHSnapshot()
        for i in 0..<5 {
            s.dues.append(
                LHDue(
                    id: "L\(i)", title: "Retard \(i)", due: Clock.date("2030-03-0\(i + 1)T00:00:00+01:00"), isLate: true
                ))
        }
        s.dues.append(LHDue(id: "F", title: "Loin", due: Clock.date("2030-04-20T09:00:00+01:00"), hasTime: true))
        s.validities = [LHValidity(name: "Loin", days: 90), LHValidity(name: "Bientôt", days: 5)]
        return s
    }

    @Test func lateListShowsEveryLateDueWhenThereIsRoomAndBeyondTheHorizonIsDropped() {
        let cards = LHPlan.dues(ctx(lateSnapshot()))
        guard case .list(let items) = cards[0].kind else {
            Issue.record("pas de liste")
            return
        }
        // Un en-tête et les cinq retards, sans « + N autres » : la place le permet.
        #expect(items.count == 1 + 5)
        #expect(
            !cards.contains {
                if case .list(let i) = $0.kind {
                    i.contains { if case .row(let r) = $0 { r.title == "Loin" && r.time == "09:00" } else { false } }
                } else {
                    false
                }
            })
        guard case .list(let v) = cards[1].kind, v.count == 1, case .row(let r) = v[0] else {
            Issue.record("validités")
            return
        }
        #expect(r.title == "Bientôt" && r.detail == "expire dans 5 j" && r.detailTone == .late)
    }

    @Test func lateListIsCutByTheHeightNotByAConstant() {
        // 5 retards + validités : de moins en moins de lignes à mesure que la page raccourcit, jamais plus haut qu'elle.
        var counts: [Int] = []
        for height in [460, 300, 200] as [CGFloat] {
            let cards = LHPlan.dues(ctx(lateSnapshot(), height: height))
            guard case .list(let items) = cards[0].kind else {
                Issue.record("pas de liste")
                return
            }
            counts.append(items.filter { if case .row = $0 { true } else { false } }.count)
            let total = cards.reduce(CGFloat(0)) { $0 + $1.height } + DrawerLayout.spacing * CGFloat(cards.count - 1)
            #expect(total <= height)
            if counts.last! < 5 { #expect(items.last == .more(DrawerText.more(5 - counts.last!))) }
        }
        #expect(counts[0] == 5 && counts[0] >= counts[1] && counts[1] > counts[2])
    }

    @Test func emptyDues() {
        #expect(LHPlan.dues(ctx(LHSnapshot()))[0].kind == .text("Aucune échéance dans les 14 jours."))
    }

    @Test func longListsFitTheHeightWithMoreLine() {
        var s = LHSnapshot()
        for i in 0..<40 {
            s.dues.append(
                LHDue(
                    id: "D\(i)", title: "Tâche \(i)", due: Clock.date("2030-03-1\(3 + i % 4)T09:00:00+01:00"),
                    hasTime: true))
        }
        let cards = LHPlan.dues(ctx(s, height: 400))
        #expect(cards.count == 1 && cards[0].height <= 400)
        guard case .list(let items) = cards[0].kind, case .more(let more)? = items.last else {
            Issue.record("pas de « + N autres »")
            return
        }
        let rows = items.filter { if case .row = $0 { true } else { false } }.count
        // Rien ne se perd : les lignes montrées et le compte annoncé font les 40 ; aucun en-tête orphelin.
        #expect(more == DrawerText.more(40 - rows) && rows > 5)
        if case .header? = items.dropLast().last { Issue.record("en-tête orphelin") }
    }

    // MARK: Courrier

    @Test func mailShowsCountersAndCleanTitles() throws {
        var snap = try Fixture.snapshot()
        snap.mail.tasks[0].due = nil
        let cards = LHPlan.mail(ctx(snap))
        #expect(cards[0].kind == .stat(value: "1", detail: "24 dernières heures", detailTone: .faint))
        #expect(cards[1].kind == .stat(value: "4", detail: "24 dernières heures", detailTone: .faint))
        guard case .list(let items) = cards[2].kind, case .row(let r) = items[0] else {
            Issue.record("tâches")
            return
        }
        #expect(r.title == "Service d'exemple · déposer le document")
        #expect(r.detail == "sans échéance")
        #expect(!cards.contains { if case .note = $0.kind { true } else { false } })
    }

    @Test func sensitiveTitlesAreMaskedWhenAsked() throws {
        var s = try Fixture.snapshot()
        s.mail.tasks[0].due = nil
        for (reason, text) in [
            (LHMaskReason.screenSharing, "1 tâche de mails — masquée pendant le partage d'écran"),
            (.discreetMode, "1 tâche de mails — masquée en mode discret"),
        ] {
            let cards = LHPlan.mail(ctx(s, privacy: LHPrivacy(maskReason: reason)))
            #expect(cards.contains { $0.kind == .text(text) })
            #expect(!cards.contains { if case .list = $0.kind { true } else { false } })
            #expect(!"\(cards)".contains("déposer le document"))
        }
        // Une tâche non sensible reste visible.
        var open = s
        open.mail.tasks.append(LHMailTask(id: "N", title: "📧 Tâche neutre", isSensitive: false))
        let cards = LHPlan.mail(ctx(open, privacy: LHPrivacy(maskReason: .discreetMode)))
        #expect("\(cards)".contains("Tâche neutre") && !"\(cards)".contains("déposer le document"))
    }

    @Test func mailTasksFollowTheHeight() {
        var s = LHSnapshot()
        s.mail.tasks = (0..<20).map { LHMailTask(id: "T\($0)", title: "📧 Tâche \($0)", isSensitive: false) }
        var shown: [Int] = []
        for height in [460, 300] as [CGFloat] {
            let cards = LHPlan.mail(ctx(s, height: height))
            let total = DrawerLayout.height(
                of: DrawerLayout.rows(
                    of: cards.enumerated().map { DrawerCardSpec(id: $0, size: $1.size, height: $1.height) }))
            #expect(total <= height)
            guard let list = cards.last(where: { if case .list = $0.kind { true } else { false } }),
                case .list(let items) = list.kind, case .more(let more)? = items.last
            else {
                Issue.record("pas de « + N autres »")
                return
            }
            let rows = items.filter { if case .row = $0 { true } else { false } }.count
            #expect(more == DrawerText.more(20 - rows))
            shown.append(rows)
        }
        #expect(shown[0] > shown[1] && shown[1] >= 2)
        // Assez de place : tout est montré, sans « + N autres ».
        let all = LHPlan.mail(ctx(s, height: 1200))
        guard case .list(let items) = all[2].kind else {
            Issue.record("pas de liste")
            return
        }
        #expect(items.count == 20)
    }

    // MARK: Courrier : échéances et groupes

    private func mailTask(_ id: String, _ title: String, due: Date? = nil, sensitive: Bool = false) -> LHMailTask {
        LHMailTask(id: id, title: title, due: due, isSensitive: sensitive)
    }

    private func mailItems(_ s: LHSnapshot, expanded: Set<String> = [], privacy: LHPrivacy = .open) -> [LHListItem] {
        var c = ctx(s, privacy: privacy, height: 1200)
        c.expandedMailGroups = expanded
        for card in LHPlan.mail(c) { if case .list(let items) = card.kind { return items } }
        return []
    }

    @Test func mailSourceIsAfterTheLastDot() {
        #expect(MailGrouping.source(of: "Mandat · agence dureux") == "agence dureux")
        #expect(MailGrouping.source(of: "A · B ·  Source  ") == "Source")
        #expect(MailGrouping.action(of: "A · B · Source") == "A · B")
        #expect(MailGrouping.source(of: "Sans source") == nil)
        #expect(MailGrouping.source(of: "Titre · ") == nil)
        #expect(MailGrouping.action(of: "Sans source") == "Sans source")
    }

    @Test func datedMailTasksStayInDues() {
        var s = LHSnapshot()
        s.mail.tasks = [mailTask("A", "📧 Une · X", due: Clock.now), mailTask("B", "📧 Deux · Y")]
        let items = mailItems(s)
        #expect(items.count == 1)
        guard case .row(let r) = items[0] else {
            Issue.record("ligne")
            return
        }
        #expect(r.task?.id == "B")
    }

    @Test func onlyDatedTasksSaysSo() {
        var s = LHSnapshot()
        s.mail.tasks = [mailTask("A", "📧 Une · X", due: Clock.now)]
        let cards = LHPlan.mail(ctx(s))
        #expect(cards.contains { $0.kind == .text("Les tâches datées sont dans Échéances.") })
        #expect(!cards.contains { $0.kind == .text("Rien ne t'attend dans tes mails.") })
    }

    @Test func sameSourceMakesAGroup() {
        var s = LHSnapshot()
        s.mail.tasks = [
            mailTask("1", "📧 Mandat · Agence Dureux"), mailTask("2", "📧 Autre · Banque"),
            mailTask("3", "📧 Visite · agence dureux"), mailTask("4", "📧 Sans source"),
        ]
        let items = mailItems(s)
        #expect(items.count == 3)
        guard case .group(let g) = items[0], case .row(let other) = items[1], case .row(let alone) = items[2] else {
            Issue.record("forme")
            return
        }
        #expect(g.count == 2 && g.source == "Agence Dureux" && !g.expanded)
        #expect(other.title == "Autre · Banque" && alone.title == "Sans source")
        #expect(LHSizing.itemHeight(.group(g)) == LHSizing.rowLine)
        #expect(LHSizing.listHeight(items) == LHSizing.rowLine + 2 * LHSizing.stackedRowLine + 2 * LHSizing.listSpacing)
    }

    @Test func expandedGroupShowsTasksWithoutSource() {
        var s = LHSnapshot()
        s.mail.tasks = [mailTask("1", "📧 Mandat · Dureux"), mailTask("2", "📧 Visite · dureux")]
        let key = MailGrouping.key(of: "Dureux")
        let items = mailItems(s, expanded: [key])
        #expect(items.count == 3)
        guard case .group(let g) = items[0], case .row(let a) = items[1], case .row(let b) = items[2] else {
            Issue.record("forme")
            return
        }
        #expect(g.expanded && a.title == "Mandat" && b.title == "Visite" && a.indented && b.indented)
        #expect(a.task?.id == "1" && a.task?.fromMail == true)
        #expect(
            LHSizing.listHeight(items) == LHSizing.rowLine + 2 * LHSizing.stackedRowLine + 2 * LHSizing.listSpacing)
    }

    @Test func sensitiveTasksNeverJoinAVisibleGroup() {
        var s = LHSnapshot()
        s.mail.tasks = [
            mailTask("1", "📧 A · Dureux", sensitive: true), mailTask("2", "📧 B · Dureux"),
            mailTask("3", "📧 C · Dureux", due: Clock.now, sensitive: true),
        ]
        let masked = LHPrivacy(maskReason: .discreetMode)
        let items = mailItems(s, privacy: masked)
        #expect(items.count == 1)
        guard case .row(let r) = items[0] else {
            Issue.record("une ligne seule")
            return
        }
        #expect(r.title == "B · Dureux")
        let cards = LHPlan.mail(ctx(s, privacy: masked, height: 1200))
        #expect(cards.contains { $0.kind == .text("1 tâche de mails — masquée en mode discret") })
        #expect(!"\(cards)".contains("A · Dureux"))
    }

    @Test func foldedGroupCountsInMoreLine() {
        var s = LHSnapshot()
        s.mail.tasks =
            (0..<4).map { mailTask("G\($0)", "📧 T\($0) · Gros") }
            + (0..<10).map { mailTask("S\($0)", "📧 S\($0)") }
        var c = ctx(s, height: 300)
        c.expandedMailGroups = []
        let cards = LHPlan.mail(c)
        guard let list = cards.last(where: { if case .list = $0.kind { true } else { false } }),
            case .list(let items) = list.kind, case .more(let more)? = items.last
        else {
            Issue.record("pas de « + N autres »")
            return
        }
        let shown = items.reduce(0) { $0 + $1.hiddenTasks }
        #expect(more == DrawerText.more(14 - shown))
    }

    @Test func emptyMail() {
        let cards = LHPlan.mail(ctx(LHSnapshot()))
        #expect(cards.contains { $0.kind == .text("Rien ne t'attend dans tes mails.") })
    }

    @Test func listNames() {
        #expect(ListName.display("🎓 Études") == "Études")
        #expect(ListName.display("Inbox") == "Inbox")
        #expect(ListName.display("📥") == nil)
        #expect(ListName.toneIndex("Études", count: 6) == ListName.toneIndex("📚 Etude", count: 6))
        #expect(ListName.toneIndex("Courses", count: 6) == ListName.toneIndex("Courses", count: 6))
        #expect((0..<6).contains(ListName.toneIndex("Autre chose", count: 6)))
    }
}
