import Foundation
import PhareCore

extension LHPlan {
    /// Jours couverts par la page « Échéances ».
    public static let dueHorizonDays = 14
    /// Validités montrées : celles qui expirent dans ce nombre de jours.
    public static let validityHorizonDays = 30
    /// Nombre d'échéances en retard détaillées (les plus anciennes) ; les autres sont comptées.
    public static let lateShown = 3

    /// Cartes de la page « Échéances » : en retard, puis les 14 jours groupés par jour, puis les validités.
    /// Sans photo : rien (la page n'existe pas encore).
    public static func dues(_ c: Context) -> [LHCard] {
        guard let snapshot = c.snapshot else { return [] }
        let cal = c.calendar
        let seen = c.seen
        let startOfToday = cal.startOfDay(for: c.now)
        let horizon = cal.date(byAdding: .day, value: dueHorizonDays, to: startOfToday) ?? c.now

        let sorted = snapshot.dues.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        let late = sorted.filter { $0.isLate || ($0.due.map { $0 < startOfToday } ?? false) }
        let lateIDs = Set(late.map(\.id))
        let coming = sorted.filter { d in
            !lateIDs.contains(d.id) && (d.due.map { $0 < horizon } ?? true)
        }

        var items: [LHListItem] = []
        if !late.isEmpty {
            items.append(.header(String(localized: "En retard"), tone: .late))
            for d in late.prefix(lateShown) {
                let day = d.due.map { LHFormat.weekday($0, calendar: cal, locale: c.locale) } ?? ""
                items.append(
                    .row(
                        LHRow(
                            time: day, timeTone: .late, title: d.title, list: ListName.display(d.list))))
            }
            if late.count > lateShown { items.append(.more(String(localized: "+ \(late.count - lateShown) autres"))) }
        }
        var lastDay: Date?
        for d in coming {
            let day = d.due.map { cal.startOfDay(for: $0) }
            if day != lastDay || items.isEmpty {
                let label = day.map { LHFormat.dayLabel($0, now: c.now, calendar: cal, locale: c.locale) }
                items.append(.header(label ?? String(localized: "Sans date"), tone: .normal))
                lastDay = day
            }
            let time =
                d.due.map { d.hasTime ? Agenda.clock($0, calendar: cal) : String(localized: "journée") }
                ?? ""
            items.append(
                .row(
                    LHRow(
                        time: time, timeTone: d.hasTime ? .normal : .faint, title: d.title,
                        list: ListName.display(d.list))))
        }

        var cards: [LHCard] = []
        let label = String(localized: "14 prochains jours")
        if items.isEmpty {
            cards.append(
                LHCard(label: label, seen: seen, kind: .text(String(localized: "Aucune échéance dans les 14 jours."))))
        } else {
            let parts = LHSizing.chunks(items, maxHeight: c.availableHeight)
            for (i, part) in parts.enumerated() {
                cards.append(
                    LHCard(
                        label: i == 0 ? label : String(localized: "\(label) (suite)"), seen: seen, kind: .list(part)))
            }
        }

        let soon = snapshot.validities.filter { ($0.days ?? Int.max) <= validityHorizonDays }
            .sorted { ($0.days ?? 0) < ($1.days ?? 0) }
        if !soon.isEmpty {
            let rows = soon.map { v -> LHListItem in
                let days = v.days ?? 0
                let text =
                    days < 0
                    ? String(localized: "expirée")
                    : days == 0 ? String(localized: "expire aujourd'hui") : String(localized: "expire dans \(days) j")
                return .row(LHRow(title: v.name, detail: text, detailTone: days <= 7 ? .late : .normal))
            }
            cards.append(LHCard(label: String(localized: "Validités"), seen: seen, kind: .list(rows)))
        }
        return cards + footerNotes(c)
    }

}

/// Noms de listes (Rappels) tels qu'on les montre : sans le symbole ou l'emoji de tête.
public enum ListName {
    public static func display(_ name: String) -> String? {
        let cleaned = String(name.drop { !$0.isLetter && !$0.isNumber }).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? nil : cleaned
    }

    /// Une teinte stable pour une liste : indice dans une palette douce, 0 à `count - 1`. Quelques noms courants
    /// ont toujours la même ; les autres tombent sur une teinte fixée par le nom.
    public static func toneIndex(_ name: String, count: Int) -> Int {
        let key = (display(name) ?? name).lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let known: [(String, Int)] = [("etude", 0), ("projet", 1), ("perso", 2), ("aviation", 3), ("golf", 4)]
        if let hit = known.first(where: { key.contains($0.0) }) { return hit.1 % max(count, 1) }
        var hash: UInt32 = 5381
        for byte in key.utf8 { hash = hash &* 33 &+ UInt32(byte) }
        return Int(hash % UInt32(max(count, 1)))
    }
}
