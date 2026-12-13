import Foundation
import PhareCore

extension LHPlan {
    /// Cartes de la page « Aujourd'hui » : prochain rendez-vous, la suite, temps libre, tâches dues.
    /// Le prochain rendez-vous est recalculé avec l'heure d'aujourd'hui : un rendez-vous fini depuis la photo
    /// laisse la place au suivant.
    public static func today(_ c: Context) -> [LHCard] {
        if let states = stateCards(c) { return states }
        guard let snapshot = c.snapshot else { return [] }
        let seen = c.seen
        var cards: [LHCard] = []

        let upcoming = ([snapshot.today.next].compactMap { $0 } + snapshot.today.following)
            .filter { $0.start != nil && ($0.end.map { $0 > c.now } ?? true) }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
        if let next = upcoming.first, let start = next.start {
            let leave = LHFormat.leave(next, now: c.now, calendar: c.calendar)
            let inProgress = start <= c.now
            cards.append(
                LHCard(
                    label: String(localized: "Prochain"), seen: seen,
                    kind: .next(
                        LHNext(
                            status: LHFormat.untilStart(next, now: c.now), statusTone: inProgress ? .soon : .soon,
                            time: Agenda.clock(start, calendar: c.calendar), title: next.title,
                            place: next.place.isEmpty ? nil : next.place, leave: leave?.text,
                            leaveLate: leave?.late ?? false, sheetReady: next.hasSheet))))
            let rest = Array(upcoming.dropFirst().prefix(DrawerTimeline.maxRows - 2))
            if !rest.isEmpty {
                let rows = rest.map { e in
                    LHListItem.row(
                        LHRow(
                            time: e.start.map { Agenda.clock($0, calendar: c.calendar) } ?? "", title: e.title,
                            detail: e.place.isEmpty ? nil : e.place))
                }
                cards.append(LHCard(label: String(localized: "La suite"), seen: seen, kind: .list(rows)))
            }
        } else {
            cards.append(
                LHCard(
                    label: String(localized: "Prochain"), seen: seen, kind: .text(String(localized: "Rien à l'agenda."))
                ))
        }

        if let free = snapshot.today.freeMinutes {
            cards.append(
                LHCard(
                    label: String(localized: "Temps libre"), seen: seen,
                    kind: .stat(
                        value: LHFormat.duration(minutes: free), detail: String(localized: "d'ici ce soir"),
                        detailTone: .faint), size: .small))
        }
        let late = snapshot.today.lateCount
        cards.append(
            LHCard(
                label: String(localized: "À faire"), seen: seen,
                kind: .stat(
                    value: "\(snapshot.today.dueCount)",
                    detail: late > 0 ? String(localized: "dont \(late) en retard") : String(localized: "aujourd'hui"),
                    detailTone: late > 0 ? .late : .faint), size: .small))
        return cards + footerNotes(c)
    }
}
