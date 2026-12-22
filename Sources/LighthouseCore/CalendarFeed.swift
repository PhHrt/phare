import Foundation

/// Ce qu'un élément du calendrier est : un vrai rendez-vous, un bloc posé par Portal (plus discret), ou une échéance
/// à heure fixe (un repère, sans durée). Un type inconnu (contrat plus récent) est écarté.
public enum LHCalendarKind: String, Equatable, Sendable {
    case appointment = "rendez_vous"
    case block = "bloc"
    case deadline = "echeance"
}

/// Un élément de `calendrier.elements`.
public struct LHCalendarItem: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    public var kind: LHCalendarKind
    public var title: String
    public var start: Date
    /// Nil pour une échéance.
    public var end: Date?
    public var isAllDay: Bool
    public var place: String
    /// Le titre peut nommer quelqu'un ou quelque chose de privé : à masquer pendant un partage d'écran.
    public var isSensitive: Bool

    public init(
        id: String = "", kind: LHCalendarKind = .appointment, title: String = "", start: Date, end: Date? = nil,
        isAllDay: Bool = false, place: String = "", isSensitive: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.place = place
        self.isSensitive = isSensitive
    }

    private enum K: String, CodingKey { case id, type, titre, debut, fin, journee_entiere, lieu, sensible }

    private struct Unreadable: Error {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        guard let kind = LHCalendarKind(rawValue: c.value(.type, "")), let start = c.date(.debut) else {
            throw Unreadable()
        }
        // Sans indication, on masque : mieux vaut cacher un titre inoffensif qu'en montrer un privé.
        self.init(
            id: c.value(.id, ""), kind: kind, title: c.value(.titre, ""), start: start, end: c.date(.fin),
            isAllDay: c.value(.journee_entiere, false), place: c.value(.lieu, ""),
            isSensitive: c.value(.sensible, true))
    }

    /// Dernier jour (début de journée) couvert : la fin d'un événement de journée entière est inclusive
    /// (« 23:59:59 ») ou tombe à minuit pile (exclusive) ; dans les deux cas, ce n'est pas un jour de plus.
    func lastDay(_ calendar: Calendar) -> Date {
        let first = calendar.startOfDay(for: start)
        guard let end else { return first }
        return max(first, calendar.startOfDay(for: end.addingTimeInterval(-1)))
    }
}

/// `calendrier` : aujourd'hui et les jours suivants, en un seul flux d'éléments.
public struct LHCalendar: Equatable, Sendable, Decodable {
    public var items: [LHCalendarItem]
    /// Le fuseau de Paris (ou autre) à garder sous les yeux quand le Mac est ailleurs ; nil : rien à montrer.
    public var secondZone: LHSecondZone?

    public init(items: [LHCalendarItem] = [], secondZone: LHSecondZone? = nil) {
        self.items = items
        self.secondZone = secondZone
    }

    private enum K: String, CodingKey { case elements, second_fuseau }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(items: c.list(.elements), secondZone: c.value(.second_fuseau, nil as LHSecondZone?))
    }
}
