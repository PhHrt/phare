import Foundation
import PhareCore
import Testing

@testable import LighthouseCore

@Suite("Lot 3 : À caser, habitudes, question du jour, gestes")
struct HabitsTests {
    func ctx(
        _ snapshot: LHSnapshot?, status: FeedStatus = .live, privacy: LHPrivacy = .open, gestures: Bool = true,
        feedback: LHFeedback? = nil, height: CGFloat = 700
    ) -> LHPlan.Context {
        .init(
            snapshot: snapshot, status: status, privacy: privacy, now: Clock.now, availableHeight: height,
            calendar: Clock.calendar, locale: Clock.locale, gestures: gestures, feedback: feedback)
    }

    func proposal(_ i: Int, sensitive: Bool = false) -> LHProposal {
        LHProposal(
            id: "habitude:h\(i)@x", habit: "h\(i)", glyph: "•", title: "H\(i)", phrase: "p", reason: "r",
            actions: ["poser", "plus_tard"], isSensitive: sensitive)
    }

    // MARK: Décodage

    @Test func decodesProposalsFromTheFixture() throws {
        let s = try Fixture.snapshot()
        let p = try #require(s.toCast.first)
        #expect(p.id == "habitude:vol@2030-03-15T09:00" && p.habit == "vol" && p.title == "Vol")
        #expect(p.conditions == "vent 5 kt, ciel dégagé ou haut, sec")
        #expect(p.start == Clock.date("2030-03-15T09:00:00+01:00"))
        #expect(p.otherSlots.count == 2 && p.otherSlots[0].end == Clock.date("2030-03-15T12:00:00+01:00"))
        #expect(p.actions == ["poser", "autre_heure", "plus_tard", "pas_cette_fois", "pas_utile", "ouvrir"])
        #expect(p.score == 1.5 && p.isFeatured && !p.isSensitive && !p.isShort)
        #expect(
            p.external
                == LHExternalAction(label: "Ouvrir la réservation", url: "https://reservation.exemple.invalid/avion"))
    }

    @Test func decodesHabitsAndQuestionFromTheFixture() throws {
        let s = try Fixture.snapshot()
        let h = try #require(s.habits.first)
        #expect(h.id == "russe" && h.isDueToday && h.state == "probable" && !h.isLate && !h.isPaused)
        #expect(h.streak == LHStreak(value: 1, unit: "jours"))
        #expect(h.week.days.count == 7 && h.week.done == 1 && h.week.target == 7)
        #expect(h.week.days[1] == LHWeekDay(day: "2030-03-12", state: "probable"))
        #expect(h.goal == LHGoal(value: 30, target: 30, unit: "min", step: 5))
        #expect(h.actions == ["fait", "version_courte", "pas_fait"])
        #expect(
            s.today.question
                == LHQuestion(
                    id: "fait:russe@2030-03-12", text: "Russe fait ce matin ?",
                    actions: ["fait", "version_courte", "pas_fait"]))
    }

    @Test func anOlderServerWithoutTheNewFieldsStillDecodes() throws {
        let s = try LHSnapshot.decode(Data(#"{"version": 1, "aujourdhui": {"dues": 1}}"#.utf8))
        #expect(s.toCast.isEmpty && s.habits.isEmpty && s.today.question == nil)
        let e = try LHServerState.decode(Data(#"{"pages": ["aujourdhui"]}"#.utf8))
        #expect(e.capabilities.isEmpty && !e.supports("gestes"))
    }

    @Test func pauseAndBadElementsAreTolerated() throws {
        let json = """
            {"habitudes": [{"id": "a", "pause": {"du": "2030-03-01", "au": "2030-03-20", "raison": "x"}},
                           {"id": "b", "pause": null, "serie": "rien", "semaine": 3}, 5],
             "a_caser": [{"id": "p", "actions": "poser", "autres_creneaux": [{"debut": "?"}, 2]}, "x"]}
            """
        let s = try LHSnapshot.decode(Data(json.utf8))
        #expect(s.habits.map(\.id) == ["a", "b"])
        #expect(s.habits[0].isPaused && !s.habits[1].isPaused)
        #expect(s.habits[1].streak == nil && s.habits[1].week == LHWeek())
        #expect(s.toCast.count == 1 && s.toCast[0].actions.isEmpty && s.toCast[0].otherSlots.count == 1)
    }

    @Test func shiftingMovesProposals() throws {
        let s = try Fixture.snapshot()
        let moved = s.shifted(by: 3600)
        #expect(moved.toCast[0].start == s.toCast[0].start?.addingTimeInterval(3600))
        #expect(moved.toCast[0].otherSlots[1].start == s.toCast[0].otherSlots[1].start?.addingTimeInterval(3600))
    }

    // MARK: Gestes (exemples de geste.json)

    func examples() throws -> [[String: Any]] {
        let root = try #require(JSONSerialization.jsonObject(with: Fixture.data("geste")) as? [String: Any])
        return try #require(root["exemples"] as? [[String: Any]])
    }

    @Test func everyGestureExampleParses() throws {
        let all = try examples()
        #expect(all.count == 21)  // gestes d'habitudes, de tâches (lot 2) et de doublons
        for e in all {
            let status = try #require(e["statut"] as? Int)
            let reply = try #require(e["reponse"] as? [String: Any])
            let result = LHGestureResult.parse(status: status, data: try JSONSerialization.data(withJSONObject: reply))
            switch (status, result) {
            case (200, .done(let r)):
                #expect(!r.message.isEmpty)
                #expect(r.isUndoable == (reply["annulable"] as? Bool))
                #expect(r.isUndoable == (r.undoID != nil))
            case (409, .conflict(let message, let proposals)):
                #expect(message == "Ce créneau vient d'être pris.")
                #expect(proposals.count == 1 && proposals[0].habit == "vol" && proposals[0].isFeatured)
            case (400, .rejected(let message)):
                #expect(
                    message.hasPrefix("geste inconnu") || message == "tâche inconnue" || message == "groupe inconnu"
                        || message == "envoi inconnu")
            default: Issue.record("statut \(status) mal lu : \(result)")
            }
        }
    }

    @Test func requestBodiesMatchTheExamples() throws {
        func body(_ r: LHGestureRequest) throws -> [String: Any] {
            let data = try #require(r.body())
            return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let poser = try body(LHGestureRequest(gesture: "poser", proposalID: "habitude:vol@2030-03-15T09:00"))
        #expect(
            poser as NSDictionary
                == ["geste": "poser", "id_proposition": "habitude:vol@2030-03-15T09:00"] as NSDictionary)
        let slot = LHSlot(start: Clock.date("2030-03-15T10:00:00+01:00"), end: Clock.date("2030-03-15T12:00:00+01:00"))
        let other = try body(LHGestureRequest(gesture: "poser", proposalID: "p", slot: slot))
        let creneau = try #require(other["creneau"] as? [String: String])
        #expect(Set(creneau.keys) == ["debut", "fin"])
        #expect(ISODate.parse(creneau["debut"] ?? "") == slot.start && ISODate.parse(creneau["fin"] ?? "") == slot.end)
        let fait = try body(LHGestureRequest(gesture: "fait", habit: "russe", day: "2030-03-12", value: 20))
        #expect(fait["habitude"] as? String == "russe" && fait["jour"] as? String == "2030-03-12")
        #expect(fait["valeur"] as? Double == 20)
        let undo = try body(.undo("3f9c2a1b77"))
        #expect(undo as NSDictionary == ["geste": "annuler", "id_action": "3f9c2a1b77"] as NSDictionary)
    }

    @Test func otherStatusesAreReadable() {
        #expect(LHGestureResult.parse(status: 401, data: Data()) == .unauthorized)
        #expect(
            LHGestureResult.parse(status: 400, data: Data(#"{"erreur": "nope"}"#.utf8)) == .rejected(message: "nope"))
        #expect(
            LHGestureResult.parse(status: 500, data: Data("???".utf8))
                == .rejected(message: "Portal n'a pas pu faire ça."))
        // 200 « annulable » sans identifiant : pas de ↶.
        let r = LHGestureResult.parse(
            status: 200, data: Data(#"{"ok": true, "message": "ok", "annulable": true}"#.utf8))
        #expect(r == .done(LHGestureReply(message: "ok", isUndoable: false, undoID: nil)))
        #expect(
            LHGestureResult.parse(status: 409, data: Data("{}".utf8))
                == .conflict(message: "Ce créneau vient d'être pris.", proposals: []))
    }

    @Test func feedbackLifetimes() {
        #expect(LHFeedback(message: "x", undoID: "a").lifetime == 30)
        #expect(LHFeedback(message: "x").lifetime == 5)
    }

    @Test func aConflictReplacesTheProposals() throws {
        var feed = FeedState(paired: true)
        feed.apply(snapshot: LHSnapshot(toCast: [proposal(1)]), etag: nil, now: Clock.now)
        feed.replaceProposals([proposal(2), proposal(3)])
        #expect(feed.snapshot?.toCast.map(\.habit) == ["h2", "h3"])
    }

    // MARK: Page À caser

    @Test func castPageShowsTheFeaturedProposalWithItsButtons() throws {
        let cards = LHPlan.cast(ctx(try Fixture.snapshot()))
        let first = try #require(cards.first)
        guard case .proposal(let p) = first.kind else {
            Issue.record("pas une proposition")
            return
        }
        #expect(p.isFeatured && p.title == "Vol" && p.conditions != nil)
        #expect(p.main.map(\.label) == ["Poser", "Autre heure", "Ouvrir"])
        #expect(p.quiet.map(\.label) == ["Plus tard", "Pas cette fois", "Pas utile"])
        guard case .choose(let choices) = p.main[1].effect else {
            Issue.record("pas un menu")
            return
        }
        #expect(choices.map(\.label) == ["10:00 – 12:00", "11:00 – 13:00"])
        #expect(choices[0].request.gesture == "poser" && choices[0].request.slot != nil)
        guard case .open(let url) = p.main[2].effect else {
            Issue.record("pas un lien")
            return
        }
        #expect(url.host == "reservation.exemple.invalid")
        #expect(cards.first?.height == LHSizing.chrome + p.contentHeight)
    }

    @Test func castPageKeepsOrderAndLimitsToThree() {
        let snap = LHSnapshot(toCast: (1...5).map { proposal($0) })
        let cards = LHPlan.cast(ctx(snap))
        let titles = cards.compactMap { c -> String? in
            if case .proposal(let p) = c.kind { return p.title }
            return nil
        }
        #expect(titles == ["H1", "H2", "H3"])
        if case .proposal(let first) = cards[0].kind, case .proposal(let second) = cards[1].kind {
            #expect(first.isFeatured && !second.isFeatured && cards[0].height > cards[1].height)
        }
    }

    @Test func castPageWithoutGesturesHasNoWriteButtonsButKeepsOpen() throws {
        let cards = LHPlan.cast(ctx(try Fixture.snapshot(), gestures: false))
        let first = try #require(cards.first)
        guard case .proposal(let p) = first.kind else {
            Issue.record("pas une proposition")
            return
        }
        #expect(p.main.map(\.label) == ["Ouvrir"] && p.quiet.isEmpty)
    }

    @Test func castPageEmptyAndMasked() {
        let empty = LHPlan.cast(ctx(LHSnapshot()))
        #expect(empty.first?.kind == .text("Rien à caser : tes habitudes sont à jour."))
        let sensitive = LHSnapshot(toCast: [proposal(1, sensitive: true), proposal(2)])
        let masked = LHPlan.cast(ctx(sensitive, privacy: LHPrivacy(maskReason: .screenSharing)))
        #expect(masked.count == 2)
        #expect(
            masked.contains {
                $0.kind == .text("1 proposition — masquée pendant le partage d'écran")
            })
        let two = LHSnapshot(toCast: [proposal(1, sensitive: true), proposal(2, sensitive: true), proposal(3)])
        let maskedTwo = LHPlan.cast(ctx(two, privacy: LHPrivacy(maskReason: .discreetMode)))
        #expect(maskedTwo.contains { $0.kind == .text("2 propositions — masquées en mode discret") })
        #expect(LHPlan.cast(ctx(nil)).isEmpty)
    }

    // MARK: À caser : la carte Habitudes en complément

    func todayHabits(_ n: Int) -> [LHHabit] {
        (1...n).map { LHHabit(id: "h\($0)", title: "H\($0)", isDueToday: true, actions: ["fait"]) }
    }

    func kinds(_ cards: [LHCard]) -> [String] {
        cards.map {
            switch $0.kind {
            case .proposal: "proposal"
            case .habits: "habits"
            case .text: "text"
            case .feedback: "feedback"
            default: "autre"
            }
        }
    }

    @Test func castPageCompletesWithHabitsWhenTheyFit() {
        let snap = LHSnapshot(toCast: [proposal(1)], habits: todayHabits(2))
        let cards = LHPlan.cast(ctx(snap, height: 460))
        #expect(kinds(cards) == ["proposal", "habits"])
        #expect(cards.reduce(CGFloat(0)) { $0 + $1.height } + DrawerLayout.spacing <= 460)
        // Trop juste pour la carte Habitudes (même une seule ligne) : elle n'est pas ajoutée.
        #expect(kinds(LHPlan.cast(ctx(snap, height: 260))) == ["proposal"])
        // Pas d'habitude du jour : rien à ajouter.
        let none = LHSnapshot(toCast: [proposal(1)], habits: [LHHabit(id: "x", isDueToday: false)])
        #expect(kinds(LHPlan.cast(ctx(none, height: 460))) == ["proposal"])
    }

    @Test func castHabitsCardShrinksWithTheRoomLeft() {
        let snap = LHSnapshot(toCast: [proposal(1)], habits: todayHabits(6))
        func habitsRows(_ height: CGFloat) -> Int? {
            for c in LHPlan.cast(ctx(snap, height: height)) {
                if case .habits(let h) = c.kind { return h.rows.count }
            }
            return nil
        }
        let tall = habitsRows(1200)
        let mid = habitsRows(460)
        #expect(tall == 6 && (mid ?? 0) >= 1 && (mid ?? 9) < 6)
    }

    @Test func castPageWithoutProposalShowsHabitsAlone() {
        let snap = LHSnapshot(habits: todayHabits(2))
        #expect(LHPlan.hasCastContent(snap, hasFeedback: false))
        #expect(kinds(LHPlan.cast(ctx(snap))) == ["habits"])
        // Ni proposition, ni habitude du jour, ni message : la page n'existe pas.
        #expect(!LHPlan.hasCastContent(LHSnapshot(), hasFeedback: false))
        #expect(
            !LHPlan.hasCastContent(
                LHSnapshot(habits: [LHHabit(id: "p", isDueToday: true, isPaused: true)]), hasFeedback: false))
        #expect(!LHPlan.hasCastContent(nil, hasFeedback: true))
        #expect(LHPlan.hasCastContent(LHSnapshot(), hasFeedback: true))
        #expect(LHPlan.hasCastContent(LHSnapshot(toCast: [proposal(1)]), hasFeedback: false))
    }

    @Test func feedbackComesFirstWithUndo() {
        let f = LHFeedback(message: "Vol posé vendredi à 9 h.", undoID: "3f9c2a1b77")
        let cards = LHPlan.cast(ctx(LHSnapshot(), feedback: f))
        guard case .feedback(let line) = cards[0].kind else {
            Issue.record("pas de message")
            return
        }
        #expect(line.message == "Vol posé vendredi à 9 h.")
        #expect(line.undo?.effect == .gesture(.undo("3f9c2a1b77")))
        #expect(cards[0].height == LHSizing.feedbackLine)
        let plain = LHPlan.cast(ctx(LHSnapshot(), feedback: LHFeedback(message: "ok")))
        if case .feedback(let l) = plain[0].kind { #expect(l.undo == nil) }
    }

    // MARK: Aperçu : question du jour et habitudes

    @Test func overviewShowsQuestionNextHabitsThenStats() throws {
        let cards = LHPlan.overview(ctx(try Fixture.snapshot()))
        #expect(cards.count == 5)
        guard case .question(let q) = cards[0].kind, case .next(let next) = cards[1].kind,
            case .habits(let h) = cards[2].kind
        else {
            Issue.record("ordre inattendu")
            return
        }
        #expect(q.text == "Russe fait ce matin ?" && q.actions.map(\.label) == ["Fait", "Version courte", "Pas fait"])
        #expect(q.actions[0].effect == .gesture(LHGestureRequest(gesture: "fait", proposalID: "fait:russe@2030-03-12")))
        #expect(next.leave == "Pars maintenant · 20 min" && next.title == "Cours d'exemple")
        let row = try #require(h.rows.first)
        #expect(row.title == "Russe" && row.stateText == "probable" && row.streak == "1 jour de suite")
        #expect(row.goal == LHGoalBar(fraction: 1, text: "30 / 30 min"))
        #expect(row.dots == [.none, .probable, .upcoming, .upcoming, .upcoming, .upcoming, .upcoming])
        #expect(row.actions.map(\.label) == ["Fait", "Version courte"])
        #expect(
            row.actions[0].effect == .gesture(LHGestureRequest(gesture: "fait", habit: "russe", day: "2030-03-12")))
        #expect(cards[2].height == LHSizing.chrome + h.contentHeight)
        #expect(cards[3].kind == .stat(value: "2 h 30", detail: "d'ici ce soir", detailTone: .faint))
        #expect(cards[4].kind == .stat(value: "2", detail: "dont 1 en retard", detailTone: .late))
        #expect(cards[3].size == .small && cards[4].size == .small)
    }

    @Test func overviewFeedbackComesBeforeEverything() throws {
        let f = LHFeedback(message: "Vol posé.", undoID: "x")
        let cards = LHPlan.overview(ctx(try Fixture.snapshot(), feedback: f))
        guard case .feedback = cards[0].kind, case .question = cards[1].kind, case .next = cards[2].kind else {
            Issue.record("ordre inattendu")
            return
        }
    }

    @Test func nextCardOnlyWhenItBringsTheDepartureTime() throws {
        var s = try Fixture.snapshot()
        s.today.next?.leaveAt = nil
        let cards = LHPlan.overview(ctx(s))
        #expect(!cards.contains { if case .next = $0.kind { true } else { false } })
    }

    @Test func toDoStatIsOmittedWhenThereIsNothingToDo() throws {
        var s = try Fixture.snapshot()
        s.today.dueCount = 0
        s.today.lateCount = 0
        let cards = LHPlan.overview(ctx(s))
        #expect(cards.filter { $0.label == "À faire" }.isEmpty && cards.contains { $0.label == "Temps libre" })
    }

    @Test func overviewIsEmptyForAnOlderServerAndWithoutPhoto() {
        #expect(LHPlan.overview(ctx(LHSnapshot())).isEmpty)
        #expect(LHPlan.overview(ctx(nil)).isEmpty)
        #expect(LHPlan.overview(ctx(LHSnapshot(), status: .notPaired)).isEmpty)
    }

    @Test func habitsListOnlyTodaysAndFitsTheHeight() {
        let habits = (1...6).map { LHHabit(id: "h\($0)", title: "H\($0)", isDueToday: $0 != 2, actions: ["fait"]) }
        let tall = LHPlan.habitsCard(habits, ctx(LHSnapshot(habits: habits)))
        #expect(tall?.rows.map(\.id) == ["h1", "h3", "h4", "h5", "h6"] && tall?.more == nil)
        let short = LHPlan.habitsCard(habits, ctx(LHSnapshot(habits: habits), height: 200))
        #expect((short?.rows.count ?? 0) >= 1 && (short?.rows.count ?? 9) < 5 && short?.more != nil)
        #expect(LHPlan.habitsCard([LHHabit(id: "x", isDueToday: false)], ctx(nil)) == nil)
        #expect(LHPlan.habitsCard([LHHabit(id: "x", isDueToday: true, isPaused: true)], ctx(nil)) == nil)
    }

    @Test func overviewWithoutGesturesKeepsHabitsReadOnly() throws {
        let cards = LHPlan.overview(ctx(try Fixture.snapshot(), gestures: false))
        #expect(cards.count == 4)
        guard case .habits(let h) = cards[1].kind else {
            Issue.record("pas d'habitudes")
            return
        }
        #expect(h.rows[0].actions.isEmpty)
    }

    // MARK: Libellés

    @Test func streakWording() {
        #expect(LHFormat.streak(LHStreak(value: 5, unit: "jours")) == "5 jours de suite")
        #expect(LHFormat.streak(LHStreak(value: 1, unit: "jours")) == "1 jour de suite")
        #expect(LHFormat.streak(LHStreak(value: 3, unit: "semaines")) == "3 semaines tenues")
        #expect(LHFormat.streak(LHStreak(value: 4, unit: "séances")) == "4 séances de suite")
        #expect(LHFormat.streak(LHStreak(value: 2, unit: "seances")) == "2 séances de suite")
        #expect(LHFormat.streak(LHStreak(value: 0, unit: "jours")) == nil)
    }

    @Test func goalWording() {
        #expect(
            LHFormat.goalBar(LHGoal(value: 20, target: 30, unit: "min"))
                == LHGoalBar(fraction: 20.0 / 30.0, text: "20 / 30 min"))
        #expect(LHFormat.goalBar(LHGoal(value: 45, target: 30, unit: "min"))?.fraction == 1)
        #expect(LHFormat.goalBar(LHGoal(value: 2.5, target: 10, unit: ""))?.text == "2.5 / 10")
        #expect(LHFormat.goalBar(LHGoal(value: 1, target: 0, unit: "min")) == nil)
    }

    @Test func habitStates() {
        let states = ["a_faire", "fait", "version_courte", "pas_fait", "probable", "prevu", "pause", "?"]
        #expect(
            states.map(LHFormat.habitState)
                == ["à faire", "fait", "version courte", "pas fait", "probable", "prévu", "en pause", "à faire"])
    }

    // MARK: Liens

    @Test func onlyWebLinksOpen() {
        func url(_ s: String) -> URL? { LHExternalAction(label: "x", url: s).safeURL }
        #expect(url("https://reservation.exemple.invalid/avion") != nil)
        #expect(url("http://exemple.invalid") != nil)
        #expect(url("file:///etc/passwd") == nil)
        #expect(url("javascript:alert(1)") == nil)
        #expect(url("tel:+33100000000") == nil)
        #expect(url("https://") == nil)
        #expect(url("https://user:pw@exemple.invalid") == nil)
        #expect(url("") == nil)
        #expect(url("exemple.invalid/sans-schema") == nil)
    }

    @Test func aBadLinkDropsTheOpenButton() {
        var p = proposal(1)
        p.actions = ["poser", "ouvrir"]
        p.external = LHExternalAction(label: "x", url: "file:///etc/passwd")
        #expect(LHPlan.proposalCard(p, featured: true, canAct: true).main.map(\.label) == ["Poser"])
    }
}
