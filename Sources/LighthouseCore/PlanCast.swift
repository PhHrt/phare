import Foundation
import PhareCore

extension LHPlan {
    /// Au plus ce nombre de propositions sur la page « À caser ».
    public static let castLimit = 3

    /// Cartes de la page « À caser » : le message du dernier geste, puis au plus trois propositions dans l'ordre reçu
    /// (la première en grand), ou une phrase quand il n'y en a pas. Sans photo : rien.
    public static func cast(_ c: Context) -> [LHCard] {
        guard let snapshot = c.snapshot else { return [] }
        let seen = c.seen
        var cards = feedbackCards(c)
        let masking = c.privacy.maskReason != nil
        let shown = snapshot.toCast.filter { !(masking && $0.isSensitive) }
        let hidden = snapshot.toCast.count - shown.count
        for (i, p) in shown.prefix(castLimit).enumerated() {
            cards.append(
                LHCard(
                    label: i == 0 ? String(localized: "Proposition") : String(localized: "Aussi possible"), seen: seen,
                    kind: .proposal(
                        proposalCard(p, featured: i == 0, canAct: c.gestures, calendar: c.calendar, locale: c.locale))))
        }
        if hidden > 0 {
            // Le nombre accorde le nom et « masquée(s) » (« 1 proposition », « 2 propositions »).
            let screen = c.privacy.maskReason == .screenSharing
            let why =
                screen
                ? String(localized: "masquées pendant le partage d'écran")
                : String(localized: "masquées en mode discret")
            let note =
                hidden > 1
                ? String(localized: "\(hidden) propositions — \(why)")
                : screen
                    ? String(localized: "1 proposition — masquée pendant le partage d'écran")
                    : String(localized: "1 proposition — masquée en mode discret")
            cards.append(
                LHCard(
                    label: String(localized: "Propositions"), seen: seen,
                    kind: .text(note)))
        }
        let notes = footerNotes(c)
        // Complément : la carte « Habitudes », si elle tient sous les propositions dans la hauteur de la page.
        let habits = habitsComplement(snapshot, c, above: cards + notes, seen: seen)
        if let habits {
            cards.append(habits)
        } else if shown.isEmpty, hidden == 0 {
            cards.append(
                LHCard(
                    label: String(localized: "Habitudes"), seen: seen,
                    kind: .text(String(localized: "Rien à caser : tes habitudes sont à jour."))))
        }
        return cards + notes
    }

    /// La page « À caser » existe-t-elle ? Oui avec une proposition, un message de geste (et son ↶), ou, faute de
    /// proposition, des habitudes du jour à montrer. Sans photo : non.
    public static func hasCastContent(_ snapshot: LHSnapshot?, hasFeedback: Bool) -> Bool {
        guard let snapshot else { return false }
        return !snapshot.toCast.isEmpty || hasFeedback || !habitsDueToday(snapshot.habits).isEmpty
    }

    /// La carte « Habitudes » en complément, ou nil : pas d'habitude du jour, ou elle ne tient pas (au moins une
    /// ligne) dans `c.availableHeight` avec les cartes `above` (et l'écart entre cartes).
    static func habitsComplement(_ snapshot: LHSnapshot, _ c: Context, above: [LHCard], seen: String?) -> LHCard? {
        let used = above.reduce(0) { $0 + $1.height + DrawerLayout.spacing }
        guard let card = habitsCard(snapshot.habits, c, reserved: used) else { return nil }
        let result = LHCard(label: String(localized: "Habitudes"), seen: seen, kind: .habits(card))
        return used + result.height <= c.availableHeight ? result : nil
    }

    /// Une proposition et ses boutons. Les gestes disparaissent quand Portal ne peut pas les recevoir
    /// (ancien serveur, hors ligne) ; « Ouvrir » reste, il n'écrit rien.
    static func proposalCard(
        _ p: LHProposal, featured: Bool, canAct: Bool, calendar: Calendar = .current, locale: Locale = .current
    ) -> LHProposalCard {
        func gesture(_ name: String, label: String, style: LHAction.Style) -> LHAction {
            LHAction(
                id: "\(p.id)/\(name)", label: label, style: style,
                effect: .gesture(LHGestureRequest(gesture: name, proposalID: p.id)))
        }
        var main: [LHAction] = []
        var quiet: [LHAction] = []
        for name in p.actions {
            switch name {
            case "poser" where canAct: main.append(gesture("poser", label: String(localized: "Poser"), style: .primary))
            case "autre_heure" where canAct:
                let choices = p.otherSlots.compactMap { slot -> LHChoice? in
                    guard let label = slotLabel(slot, relativeTo: p.start, calendar: calendar, locale: locale) else {
                        return nil
                    }
                    return LHChoice(
                        label: label, request: LHGestureRequest(gesture: "poser", proposalID: p.id, slot: slot))
                }
                if !choices.isEmpty {
                    main.append(
                        LHAction(
                            id: "\(p.id)/autre_heure", label: String(localized: "Autre heure"), style: .secondary,
                            effect: .choose(choices)))
                }
            case "ouvrir":
                if let external = p.external, let url = external.safeURL {
                    main.append(
                        LHAction(
                            id: "\(p.id)/ouvrir", label: String(localized: "Ouvrir"), style: .secondary,
                            effect: .open(url), help: external.label.isEmpty ? nil : external.label))
                }
            case "plus_tard" where canAct:
                quiet.append(gesture("plus_tard", label: String(localized: "Plus tard"), style: .quiet))
            case "pas_cette_fois" where canAct:
                quiet.append(gesture("pas_cette_fois", label: String(localized: "Pas cette fois"), style: .quiet))
            case "pas_utile" where canAct:
                quiet.append(gesture("pas_utile", label: String(localized: "Pas utile"), style: .quiet))
            default: break
            }
        }
        return LHProposalCard(
            glyph: p.glyph, title: p.title, phrase: p.phrase, reason: p.reason, conditions: p.conditions,
            isFeatured: featured, main: main, quiet: quiet)
    }

    /// « 10:00 – 12:00 » (créneau du même jour que la proposition), ou « 16 mars · 10:00 – 12:00 » ailleurs.
    static func slotLabel(
        _ slot: LHSlot, relativeTo base: Date?, calendar: Calendar = .current, locale: Locale = .current
    ) -> String? {
        guard let start = slot.start else { return nil }
        let range = [start, slot.end].compactMap { $0 }.map { Agenda.clock($0, calendar: calendar) }
            .joined(separator: " – ")
        if let base, calendar.isDate(start, inSameDayAs: base) { return range }
        return "\(LHFormat.weekday(start, calendar: calendar, locale: locale)) · \(range)"
    }
}
