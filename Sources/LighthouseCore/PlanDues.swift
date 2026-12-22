import Foundation
import PhareCore

extension LHPlan {
    /// Jours couverts par la page « Échéances ».
    public static let dueHorizonDays = 14
    /// Validités montrées : celles qui expirent dans ce nombre de jours.
    public static let validityHorizonDays = 30

    /// Cartes de la page « Échéances » : en retard, puis les 14 jours groupés par jour, puis les validités. Autant de
    /// lignes que la hauteur de la page le permet (les plus proches d'abord), le reste devient « + N autres ».
    /// Sans photo : rien (la page n'existe pas encore).
    public static func dues(_ c: Context) -> [LHCard] { withFeedback(c, duesCards) }

    /// Une échéance en ligne : le rond (cocher), le clic (ouvrir le mail ou le rappel) et le menu passent par `task`.
    private static func duesTask(_ d: LHDue, _ c: Context) -> LHTaskRef? {
        taskRef(
            id: d.id, mailLink: d.mailLink, fromMail: d.mailLink != nil || d.title.hasPrefix("📧"), c)
    }

    /// Le titre d'une ligne : une échéance d'école porte 🎓 devant (même convention que le 📧 des tâches de mails).
    private static func duesTitle(_ d: LHDue) -> String { d.isSchool ? "🎓 " + d.title : d.title }

    /// Une ligne d'échéance : une tâche (rond, menu, ouverture) ou une échéance d'école (ouverture du mail seulement).
    private static func duesRow(
        _ d: LHDue, time: String, timeTone: LHTone, _ c: Context
    ) -> LHRow {
        if d.isSchool {
            // Comme pour les tâches de mails : pendant un partage d'écran, on n'ouvre pas Mail.
            let link = c.privacy.maskReason == nil && LHItemOpening.mailURL(d.mailLink) != nil ? d.mailLink : nil
            return LHRow(
                time: time, timeTone: timeTone, title: duesTitle(d), list: nil, isSchool: true, openLink: link)
        }
        return LHRow(
            time: time, timeTone: timeTone, title: d.title, list: ListName.display(d.list), task: duesTask(d, c))
    }

    private static func duesCards(_ c: Context) -> [LHCard] {
        guard let snapshot = c.snapshot else { return [] }
        let cal = c.calendar
        let seen = c.seen
        let startOfToday = cal.startOfDay(for: c.now)
        let horizon = cal.date(byAdding: .day, value: dueHorizonDays, to: startOfToday) ?? c.now

        // Une échéance d'école déjà passée n'est pas « en retard » (rien à cocher) : elle disparaît.
        let sorted = snapshot.dues.filter { !($0.isSchool && ($0.due.map { $0 < startOfToday } ?? false)) }.sorted {
            ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture)
        }
        let late = sorted.filter { $0.isLate || ($0.due.map { $0 < startOfToday } ?? false) }
        let lateIDs = Set(late.map(\.id))
        let coming = sorted.filter { d in
            !lateIDs.contains(d.id) && (d.due.map { $0 < horizon } ?? true)
        }

        var items: [LHListItem] = []
        if !late.isEmpty {
            items.append(.header(String(localized: "En retard"), tone: .late))
            for d in late {
                let day = d.due.map { LHFormat.weekday($0, calendar: cal, locale: c.locale) } ?? ""
                items.append(.row(duesRow(d, time: day, timeTone: .late, c)))
            }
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
            items.append(.row(duesRow(d, time: time, timeTone: d.hasTime ? .normal : .faint, c)))
        }

        let notes = footerNotes(c)
        let room = c.availableHeight - notes.reduce(0) { $0 + DrawerLayout.spacing + $1.height }

        // Les validités d'abord : leur hauteur est retirée de la place de la liste principale.
        let soon = snapshot.validities.filter { ($0.days ?? Int.max) <= validityHorizonDays }
            .sorted { ($0.days ?? 0) < ($1.days ?? 0) }
        var validities: LHCard?
        if !soon.isEmpty {
            let rows = soon.map { v -> LHListItem in
                let days = v.days ?? 0
                let text =
                    days < 0
                    ? String(localized: "expirée")
                    : days == 0 ? String(localized: "expire aujourd'hui") : String(localized: "expire dans \(days) j")
                return .row(LHRow(title: v.name, detail: text, detailTone: days <= 7 ? .late : .normal))
            }
            validities = LHCard(
                label: String(localized: "Validités"), seen: seen,
                kind: .list(fit(rows, maxHeight: room - DrawerLayout.spacing - minListHeight)))
        }
        let mainRoom = room - (validities.map { DrawerLayout.spacing + $0.height } ?? 0)

        var cards: [LHCard] = []
        let label = String(localized: "14 prochains jours")
        if items.isEmpty {
            cards.append(
                LHCard(label: label, seen: seen, kind: .text(String(localized: "Aucune échéance dans les 14 jours."))))
        } else {
            cards.append(LHCard(label: label, seen: seen, kind: .list(fit(items, maxHeight: mainRoom))))
        }
        if let validities { cards.append(validities) }
        return cards + notes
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
