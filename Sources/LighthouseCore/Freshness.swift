import Foundation
import PhareCore

/// Fraîcheur des données : depuis quand elles datent, dites simplement.
public enum Freshness {
    /// Au-delà, l'agenda est signalé comme ancien (« agenda vérifié à 14:05 »).
    public static let staleAfter: TimeInterval = 30 * 60

    /// « à l'instant », « il y a 12 min », « il y a 3 h », « il y a 2 j ».
    public static func age(of date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        let minutes = Int(seconds / 60)
        if minutes < 1 { return String(localized: "à l'instant") }
        if minutes < 60 { return String(localized: "il y a \(minutes) min") }
        let hours = minutes / 60
        if hours < 24 { return String(localized: "il y a \(hours) h") }
        return String(localized: "il y a \(hours / 24) j")
    }

    /// « vu à 15:40 » : la dernière fois que Portal a répondu, quand il ne répond plus.
    public static func seenAt(_ date: Date, calendar: Calendar = .current) -> String {
        String(localized: "vu à \(Agenda.clock(date, calendar: calendar))")
    }

    /// L'agenda de Portal date de plus de 30 minutes. Une date inconnue ne déclenche rien.
    public static func isAgendaStale(_ snapshot: LHSnapshot, now: Date) -> Bool {
        guard let agenda = snapshot.freshness.agenda else { return false }
        return now.timeIntervalSince(agenda) > staleAfter
    }

    /// « agenda vérifié à 14:05 », à montrer quand l'agenda est ancien.
    public static func agendaNote(_ snapshot: LHSnapshot, now: Date, calendar: Calendar = .current) -> String? {
        guard isAgendaStale(snapshot, now: now), let agenda = snapshot.freshness.agenda else { return nil }
        return String(localized: "agenda vérifié à \(Agenda.clock(agenda, calendar: calendar))")
    }
}

/// Textes de durée et d'heure du tiroir.
public enum LHFormat {
    /// 150 → « 2 h 30 », 120 → « 2 h », 45 → « 45 min ».
    public static func duration(minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return String(localized: "\(m) min") }
        let h = m / 60, rest = m % 60
        return rest == 0 ? String(localized: "\(h) h") : String(localized: "\(h) h \(String(format: "%02d", rest))")
    }

    /// Où en est un rendez-vous : « dans 25 min », « dans 1 h 30 », « en cours », « maintenant ».
    public static func untilStart(_ event: LHEvent, now: Date) -> String {
        guard let start = event.start else { return "" }
        if now >= start {
            if let end = event.end, now >= end { return String(localized: "terminé") }
            return String(localized: "en cours")
        }
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return String(localized: "maintenant") }
        return String(localized: "dans \(duration(minutes: minutes))")
    }

    /// « Pars à 16:15 · 20 min », ou « Pars maintenant » si l'heure est passée et que le rendez-vous n'a pas commencé.
    /// Nil sans heure de départ connue.
    public static func leave(_ event: LHEvent, now: Date, calendar: Calendar = .current) -> (text: String, late: Bool)?
    {
        guard let leaveAt = event.leaveAt else { return nil }
        let started = event.start.map { now >= $0 } ?? false
        let trip = event.travelMinutes.map { " · " + duration(minutes: $0) } ?? ""
        if now >= leaveAt, !started { return (String(localized: "Pars maintenant") + trip, true) }
        return (String(localized: "Pars à \(Agenda.clock(leaveAt, calendar: calendar))") + trip, false)
    }

    /// Libellé d'un jour de la liste des échéances : « Aujourd'hui », « Demain », « Jeudi 18 ».
    public static func dayLabel(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current)
        -> String
    {
        let today = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: day)
        switch calendar.dateComponents([.day], from: today, to: target).day ?? 0 {
        case 0: return String(localized: "Aujourd'hui")
        case 1: return String(localized: "Demain")
        default:
            let f = DateFormatter()
            f.calendar = calendar
            f.timeZone = calendar.timeZone
            f.locale = locale
            f.setLocalizedDateFormatFromTemplate("EEEEd")
            return f.string(from: day).capitalizedFirst
        }
    }

    /// Jour de la semaine abrégé (« mar. ») pour une échéance en retard.
    public static func weekday(_ day: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("EEE")
        return f.string(from: day)
    }

    /// « échéance lun. 15 », « sans échéance ».
    public static func dueNote(_ due: Date?, calendar: Calendar = .current, locale: Locale = .current) -> String {
        guard let due else { return String(localized: "sans échéance") }
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("EEEd")
        return String(localized: "échéance \(f.string(from: due))")
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
