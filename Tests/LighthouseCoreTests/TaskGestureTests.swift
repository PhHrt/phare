import CoreGraphics
import Foundation
import PhareCore
import Testing

@testable import LighthouseCore

@Suite("Tâches cliquables : gestes, ouverture, lignes")
struct TaskGestureTests {
    func ctx(
        _ snapshot: LHSnapshot?, privacy: LHPrivacy = .open, tasks: Bool = true, completing: Set<String> = [],
        feedback: LHFeedback? = nil, height: CGFloat = 700
    ) -> LHPlan.Context {
        .init(
            snapshot: snapshot, status: .live, privacy: privacy, now: Clock.now, availableHeight: height,
            calendar: Clock.calendar, locale: Clock.locale, feedback: feedback, tasks: tasks, completing: completing)
    }

    func rows(_ cards: [LHCard]) -> [LHRow] {
        cards.flatMap { card -> [LHRow] in
            guard case .list(let items) = card.kind else { return [] }
            return items.compactMap { if case .row(let r) = $0 { r } else { nil } }
        }
    }

    func body(_ r: LHGestureRequest) throws -> NSDictionary {
        let data = try #require(r.body())
        return try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    // MARK: Gestes

    @Test func taskGestureBodies() throws {
        #expect(try body(.complete(taskID: "T-1")) == ["geste": "terminer", "id_tache": "T-1"] as NSDictionary)
        #expect(try body(.postpone(taskID: "T-1")) == ["geste": "demain", "id_tache": "T-1"] as NSDictionary)
        #expect(try body(.notRelevant(taskID: "T-1")) == ["geste": "pas_pertinent", "id_tache": "T-1"] as NSDictionary)
        // Annuler : le même geste qu'avant, avec l'identifiant de l'action.
        #expect(
            try body(.undo("tache:T-1")) == ["geste": "annuler", "id_action": "tache:T-1"] as NSDictionary)
    }

    @Test func taskReplyParsesWithItsUndo() throws {
        let json = #"{"version":1,"ok":true,"message":"Fait.","annulable":true,"annuler":{"id_action":"tache:T-1"}}"#
        let result = LHGestureResult.parse(status: 200, data: Data(json.utf8))
        #expect(result == .done(LHGestureReply(message: "Fait.", isUndoable: true, undoID: "tache:T-1")))
    }

    @Test func tasksCapabilityComesFromTheState() throws {
        let state = try LHServerState.decode(Fixture.data("etat"))
        #expect(state.supports("taches"))
        #expect(!LHServerState().supports("taches"))
    }

    // MARK: Décodage

    @Test func mailLinkIsTolerant() throws {
        func due(_ extra: String) throws -> LHDue {
            try JSONDecoder().decode(LHDue.self, from: Data(#"{"id_tache":"T","titre":"x"\#(extra)}"#.utf8))
        }
        #expect(try due(#","lien_mail":"message://%3Ca%40b%3E""#).mailLink == "message://%3Ca%40b%3E")
        #expect(try due(#","lien_mail":null"#).mailLink == nil)
        #expect(try due("").mailLink == nil)
        #expect(try due(#","lien_mail":12"#).mailLink == nil)
        let task = try JSONDecoder().decode(
            LHMailTask.self, from: Data(#"{"id_tache":"T","titre":"x","lien_mail":"message://m"}"#.utf8))
        #expect(task.mailLink == "message://m")
    }

    @Test func fixtureCarriesTheLinks() throws {
        let s = try Fixture.snapshot()
        #expect(s.dues.first?.mailLink != nil)
        #expect(s.mail.tasks.first?.mailLink == "message://%3Cexemple-1%40exemple.invalid%3E")
    }

    // MARK: Ouverture

    @Test func mailURLOnlyForTheMessageScheme() {
        #expect(LHItemOpening.mailURL("message://%3Ca%40b%3E")?.scheme == "message")
        #expect(LHItemOpening.mailURL("https://exemple.invalid") == nil)
        #expect(LHItemOpening.mailURL("file:///etc/hosts") == nil)
        #expect(LHItemOpening.mailURL("x-apple-reminderkit://REMCDReminder/1") == nil)
        #expect(LHItemOpening.mailURL(nil) == nil)
        #expect(LHItemOpening.mailURL("") == nil)
    }

    @Test func planPrefersTheMailThenFallsBackToReminders() throws {
        let mail = try #require(
            LHItemOpening.plan(for: LHTaskRef(id: "T-1", mailLink: "message://%3Ca%40b%3E", fromMail: true)))
        #expect(mail.url.absoluteString == "message://%3Ca%40b%3E" && mail.fallbackBundleID == nil)
        let reminder = try #require(LHItemOpening.plan(for: LHTaskRef(id: "T-1")))
        #expect(reminder.url.absoluteString == "x-apple-reminderkit://REMCDReminder/T-1")
        #expect(reminder.url.host == "REMCDReminder")
        #expect(reminder.fallbackBundleID == "com.apple.reminders")
        // Un lien d'un autre schéma n'est jamais ouvert : on retombe sur le rappel.
        let bad = try #require(LHItemOpening.plan(for: LHTaskRef(id: "T-1", mailLink: "https://exemple.invalid")))
        #expect(bad.url.scheme == "x-apple-reminderkit")
        #expect(LHItemOpening.plan(for: LHTaskRef(id: "", canOpen: true)) == nil)
        #expect(LHItemOpening.plan(for: LHTaskRef(id: "T-1", canOpen: false)) == nil)
    }

    // MARK: Lignes

    @Test func duesRowsCarryTheirTask() throws {
        let everything = rows(LHPlan.dues(ctx(try Fixture.snapshot())))
        // Les validités (autre carte) n'ont pas de tâche.
        let all = everything.filter { $0.task != nil }
        #expect(all.count == 3 && everything.count == 4)
        #expect(all.allSatisfy { $0.task?.actionable == true })
        let first = try #require(all.first { $0.task?.id == "T-EXEMPLE-1" }?.task)
        #expect(first.fromMail && first.mailLink != nil)
        let plain = try #require(all.first { $0.task?.id == "T-EXEMPLE-2" }?.task)
        #expect(!plain.fromMail && plain.mailLink == nil)
        // 📧 sans lien : tirée d'un mail quand même (menu « Pas pertinent »).
        #expect(all.first { $0.task?.id == "T-EXEMPLE-9" }?.task?.fromMail == true)
    }

    @Test func mailRowsCarryTheirTaskAndMaskedOnesAreAbsent() throws {
        var s = try Fixture.snapshot()
        s.mail.tasks[0].due = nil  // datée, elle ne serait que dans Échéances
        let shown = rows(LHPlan.mail(ctx(s)))
        let task = try #require(shown.first?.task)
        #expect(task.id == "T-EXEMPLE-9" && task.fromMail && task.mailLink?.hasPrefix("message://") == true)
        #expect(rows(LHPlan.mail(ctx(s, privacy: LHPrivacy(maskReason: .discreetMode)))).isEmpty)
    }

    @Test func maskedMailTaskInDuesKeepsItsRingButDoesNotOpen() throws {
        let s = try Fixture.snapshot()
        let masked = rows(LHPlan.dues(ctx(s, privacy: LHPrivacy(maskReason: .screenSharing))))
        let task = try #require(masked.first { $0.task?.id == "T-EXEMPLE-9" }?.task)
        #expect(task.actionable && task.mailLink == nil && !task.canOpen)
        #expect(LHItemOpening.plan(for: task) == nil)
    }

    @Test func noRingWithoutTheCapability() throws {
        let s = try Fixture.snapshot()
        let all = (rows(LHPlan.dues(ctx(s, tasks: false))) + rows(LHPlan.mail(ctx(s, tasks: false))))
            .filter { $0.task != nil }
        #expect(!all.isEmpty && all.allSatisfy { $0.task?.actionable == false })
        // Le clic pour ouvrir marche quand même.
        #expect(all.allSatisfy { $0.task.flatMap(LHItemOpening.plan) != nil })
    }

    @Test func completingTaskShowsFilled() throws {
        let all = rows(LHPlan.dues(ctx(try Fixture.snapshot(), completing: ["T-EXEMPLE-2"])))
        #expect(all.first { $0.task?.id == "T-EXEMPLE-2" }?.task?.done == true)
        #expect(all.first { $0.task?.id == "T-EXEMPLE-1" }?.task?.done == false)
    }

    @Test func calendarDeadlinesGetATaskAndAppointmentsDoNot() {
        func item(_ id: String, _ kind: LHCalendarKind, _ start: String) -> LHCalendarItem {
            LHCalendarItem(id: id, kind: kind, title: "T-\(id)", start: Clock.date(start), isSensitive: false)
        }
        let s = LHSnapshot(
            calendar: LHCalendar(items: [
                item("rdv", .appointment, "2030-03-13T10:00:00+01:00"),
                item("ech", .deadline, "2030-03-13T11:00:00+01:00"),
                item("bloc", .block, "2030-03-13T14:00:00+01:00"),
            ]))
        let all = rows(LHPlan.calendar(ctx(s)))
        #expect(
            all.first { $0.title == "T-rdv" }?.task == nil && all.first { $0.title == "T-rdv" }?.opensCalendar == true)
        #expect(all.first { $0.title == "T-bloc" }?.task == nil)
        let deadline = all.first { $0.title == "T-ech" }
        #expect(deadline?.task?.id == "ech" && deadline?.task?.fromMail == false && deadline?.opensCalendar == false)
    }

    @Test func rowHeightsAreUnchanged() throws {
        let s = try Fixture.snapshot()
        let with = LHPlan.dues(ctx(s)).map(\.height)
        let without = LHPlan.dues(ctx(s, tasks: false)).map(\.height)
        #expect(with == without)
        #expect(LHSizing.rowLine == 22 && LHSizing.stackedRowLine == 46)
        #expect(LHPlan.mail(ctx(s)).map(\.height) == LHPlan.mail(ctx(s, tasks: false)).map(\.height))
    }

    // MARK: Message et ↶ sur les pages

    @Test func feedbackTopsTheTaskPagesAndTakesItsRoomFromThem() throws {
        let s = try Fixture.snapshot()
        let feedback = LHFeedback(message: "Fait.", undoID: "tache:T-1")
        for page in [LHPlan.dues, LHPlan.mail, LHPlan.calendar] {
            let plain = page(ctx(s))
            let with = page(ctx(s, feedback: feedback))
            guard case .feedback(let line)? = with.first?.kind else {
                Issue.record("pas de message en tête")
                continue
            }
            #expect(line.message == "Fait." && line.undo != nil)
            #expect(with.count == plain.count + 1)
            let total = with.reduce(0) { $0 + $1.height } + CGFloat(with.count - 1) * DrawerLayout.spacing
            #expect(total <= 700)
        }
        #expect(LHPlan.dues(ctx(s)).allSatisfy { if case .feedback = $0.kind { false } else { true } })
    }

    @Test func overviewToDoCardOpensTheDuesPage() throws {
        let cards = LHPlan.overview(ctx(try Fixture.snapshot()))
        let todo = try #require(cards.first { $0.label == "À faire" })
        #expect(todo.opensPage == LHPlan.duesPageID && LHPlan.duesPageID == "echeances")
        #expect(cards.filter { $0.opensPage != nil }.count == 1)
    }
}
