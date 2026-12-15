import CoreGraphics
import Foundation

extension LHPlan {
    /// Cartes que l'édition ajoute en tête de l'Aperçu : le message du dernier geste, la question du jour, puis la
    /// carte « Habitudes » (la liste du jour). Rien sans photo, ni pour un Portal qui n'envoie ni l'un ni l'autre.
    public static func overview(_ c: Context) -> [LHCard] {
        guard let snapshot = c.snapshot, c.status == .live || c.seen != nil else { return [] }
        var cards = feedbackCards(c)
        if let q = snapshot.today.question, let card = questionCard(q, c) {
            cards.append(LHCard(label: String(localized: "Question du jour"), seen: c.seen, kind: .question(card)))
        }
        if let habits = habitsCard(snapshot.habits, c, reserved: cards.reduce(0) { $0 + $1.height }) {
            cards.append(LHCard(label: String(localized: "Habitudes"), seen: c.seen, kind: .habits(habits)))
        }
        return cards
    }

    // MARK: Message et ↶

    /// Le message du dernier geste ; ↶ s'il peut être défait.
    static func feedbackCards(_ c: Context) -> [LHCard] {
        guard let f = c.feedback else { return [] }
        let undo = f.undoID.map {
            LHAction(
                id: "annuler", label: "↶", style: .quiet, effect: .gesture(.undo($0)),
                help: String(localized: "Annuler"))
        }
        return [LHCard(label: "", kind: .feedback(LHFeedbackLine(message: f.message, undo: undo)))]
    }

    // MARK: Question du jour

    static func questionCard(_ q: LHQuestion, _ c: Context) -> LHQuestionCard? {
        guard !q.text.isEmpty, c.gestures else { return nil }
        let labels: [(String, String, LHAction.Style)] = [
            ("fait", String(localized: "Fait"), .primary),
            ("version_courte", String(localized: "Version courte"), .secondary),
            ("pas_fait", String(localized: "Pas fait"), .quiet),
        ]
        let actions = labels.compactMap { name, label, style -> LHAction? in
            // La maquette de la spec disait « court » : on le lit comme « version_courte ».
            guard q.actions.contains(where: { $0 == name || ($0 == "court" && name == "version_courte") }) else {
                return nil
            }
            return LHAction(
                id: "\(q.id)/\(name)", label: label, style: style,
                effect: .gesture(LHGestureRequest(gesture: name, proposalID: q.id)))
        }
        return actions.isEmpty ? nil : LHQuestionCard(text: q.text, actions: actions)
    }

    // MARK: Habitudes

    /// La liste du jour, en autant de lignes que la place le permet (`reserved` : ce que les cartes au-dessus
    /// prennent déjà) ; au moins une.
    static func habitsCard(_ habits: [LHHabit], _ c: Context, reserved: CGFloat = 0) -> LHHabitsCard? {
        let today = habits.filter { $0.isDueToday && !$0.isPaused && $0.state != "pause" }
        guard !today.isEmpty else { return nil }
        let rows = today.map { habitRow($0, c) }
        let room = max(c.availableHeight - reserved - LHSizing.chrome - LHSizing.habitRowGap, 0)
        var shown = rows.count
        func fits(_ n: Int) -> Bool {
            LHHabitsCard(rows: Array(rows.prefix(n)), more: n < rows.count ? " " : nil).contentHeight <= room
        }
        while shown > 1, !fits(shown) { shown -= 1 }
        let hidden = rows.count - shown
        return LHHabitsCard(
            rows: Array(rows.prefix(shown)), more: hidden > 0 ? String(localized: "+ \(hidden) autres") : nil)
    }

    static func habitRow(_ h: LHHabit, _ c: Context) -> LHHabitRow {
        var actions: [LHAction] = []
        if c.gestures {
            let today = ISODate.day(c.now, calendar: c.calendar)
            for (name, label, style) in [
                ("fait", String(localized: "Fait"), LHAction.Style.primary),
                ("version_courte", String(localized: "Version courte"), .secondary),
            ] where h.actions.contains(name) {
                actions.append(
                    LHAction(
                        id: "\(h.id)/\(name)", label: label, style: style,
                        effect: .gesture(LHGestureRequest(gesture: name, habit: h.id, day: today))))
            }
        }
        return LHHabitRow(
            id: h.id, glyph: h.glyph, title: h.title, stateText: LHFormat.habitState(h.state),
            stateTone: LHFormat.habitTone(h), streak: h.streak.flatMap(LHFormat.streak),
            dots: h.week.days.suffix(7).map { LHFormat.dot($0.state) }, goal: h.goal.flatMap(LHFormat.goalBar),
            actions: actions)
    }
}

extension LHFormat {
    /// L'état d'une habitude, en deux mots au plus.
    public static func habitState(_ state: String) -> String {
        switch state {
        case "fait": String(localized: "fait")
        case "version_courte": String(localized: "version courte")
        case "probable": String(localized: "probable")
        case "pas_fait": String(localized: "pas fait")
        case "prevu": String(localized: "prévu")
        case "pause": String(localized: "en pause")
        default: String(localized: "à faire")
        }
    }

    static func habitTone(_ h: LHHabit) -> LHTone {
        switch h.state {
        case "fait", "version_courte": .normal
        case "a_faire": h.isLate ? .late : .soon
        default: .faint
        }
    }

    /// « 5 jours de suite », « 3 semaines tenues », « 4 séances de suite » ; rien quand il n'y a pas de série
    /// en cours (jamais une série cassée, jamais un record).
    public static func streak(_ s: LHStreak) -> String? {
        guard s.value > 0 else { return nil }
        let n = s.value
        let unit = s.unit.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        if unit.hasPrefix("sem") {
            return n == 1 ? String(localized: "1 semaine tenue") : String(localized: "\(n) semaines tenues")
        }
        if unit.hasPrefix("sea") {
            return n == 1 ? String(localized: "1 séance de suite") : String(localized: "\(n) séances de suite")
        }
        return n == 1 ? String(localized: "1 jour de suite") : String(localized: "\(n) jours de suite")
    }

    /// « 20 / 30 min » et la part faite (0 à 1). Sans cible, pas de barre.
    public static func goalBar(_ g: LHGoal) -> LHGoalBar? {
        guard g.target > 0 else { return nil }
        func n(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
        let unit = g.unit.isEmpty ? "" : " \(g.unit)"
        return LHGoalBar(fraction: min(max(g.value / g.target, 0), 1), text: "\(n(g.value)) / \(n(g.target))\(unit)")
    }

    static func dot(_ state: String) -> LHDotState {
        switch state {
        case "fait": .done
        case "version_courte": .short
        case "probable": .probable
        case "pas_fait": .missed
        case "a_venir": .upcoming
        default: .none
        }
    }
}
