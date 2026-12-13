import CoreGraphics
import Foundation

/// Une ligne de la carte « Aujourd'hui » du tiroir.
public enum DrawerTimelineItem: Equatable, Sendable, Identifiable {
    case event(AgendaEvent, inProgress: Bool)
    case flight(FlightBriefing)
    case reminder(AgendaTask)

    public var id: String {
        switch self {
        case .event(let e, _): "event-\(e.id)"
        case .flight: "flight"
        case .reminder(let t): "reminder-\(t.id)"
        }
    }

    /// Heure affichée en gras (début de l'événement, du vol, échéance du rappel).
    public var time: Date {
        switch self {
        case .event(let e, _): e.start
        case .flight(let f): f.start
        case .reminder(let t): t.due ?? .distantFuture
        }
    }

    fileprivate var order: Int {
        switch self {
        case .event: 0
        case .flight: 1
        case .reminder: 2
        }
    }
}

/// Le reste de la journée, dans l'ordre : réunions (celle en cours d'abord), vol du jour, et au plus
/// deux rappels à heure fixe.
public enum DrawerTimeline {
    public static let maxRows = 6
    public static let maxReminders = 2

    public static func items(
        events: [AgendaEvent], flight: FlightBriefing?, tasks: [AgendaTask],
        now: Date, calendar: Calendar = .current
    ) -> [DrawerTimelineItem] {
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        var items: [DrawerTimelineItem] =
            events
            .filter { !$0.isAllDay && $0.end > now && $0.start < endOfDay }
            .map { .event($0, inProgress: $0.start <= now) }
        if let flight, flight.end > now, flight.start < endOfDay { items.append(.flight(flight)) }
        let reminders =
            tasks
            .filter { $0.hasTime && ($0.due.map { $0 >= now && $0 < endOfDay } ?? false) }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
            .prefix(maxReminders)
        items += reminders.map { .reminder($0) }
        items.sort { a, b in a.time != b.time ? a.time < b.time : a.order < b.order }
        return Array(items.prefix(maxRows))
    }
}

/// Hauteurs des cartes du tiroir, calculées du contenu (comme `IslandModel.columnHeight` pour l'île).
/// Les vues posent des hauteurs fixes égales à ces constantes : l'estimation et le dessin restent d'accord.
public enum DrawerSizing {
    /// Marges de la carte (12 + 12), libellé (14) et écart sous le libellé (6).
    public static let cardChrome: CGFloat = 12 * 2 + 14 + 6
    public static let smallCard: CGFloat = 92

    // Aujourd'hui
    public static let timelineRow: CGFloat = 22
    public static let timelineSpacing: CGFloat = 6

    // Agents : nom et projet (15), activité (14), écart (3) ; sous-agent (15) ; écart entre sessions (10).
    public static let sessionHead: CGFloat = 15
    public static let sessionActivity: CGFloat = 14
    public static let sessionGap: CGFloat = 3
    public static let subagentRow: CGFloat = 15
    public static let sessionSpacing: CGFloat = 10
    public static let emptyRow: CGFloat = 22
    public static let moreLine: CGFloat = 14

    // Quota : une barre = ligne de texte (14) + écart (4) + barre (5).
    public static let quotaBar: CGFloat = 23
    public static let quotaSpacing: CGFloat = 10

    // Étagère : une rangée de vignettes (44 + libellé), au plus trois ; le bouton AirDrop est à droite.
    public static let shelfThumbnailRow: CGFloat = 62
    public static let shelfVisibleFiles = 3

    // Presse-papiers : trois dernières copies, une ligne chacune.
    public static let clipboardRow: CGFloat = 22
    public static let clipboardSpacing: CGFloat = 3
    public static let clipboardVisibleRows = 3

    // Mode édition de l'Aperçu : tuile « Ajouter une carte » et marge qui laisse la place aux boutons « − ».
    public static let editAddTile: CGFloat = 40
    public static let editInset: CGFloat = 6

    /// Carte de l'étagère : une rangée de vignettes, ou la phrase d'invite quand elle est vide.
    public static func shelfCard(files: Int) -> CGFloat {
        cardChrome + (files > 0 ? shelfThumbnailRow : emptyRow)
    }

    /// Carte du presse-papiers : une ligne par copie montrée (trois au plus), ou la phrase d'invite si rien n'est copié.
    public static func clipboardCard(items: Int) -> CGFloat {
        let n = min(max(items, 0), clipboardVisibleRows)
        guard n > 0 else { return cardChrome + emptyRow }
        return cardChrome + CGFloat(n) * clipboardRow + CGFloat(n - 1) * clipboardSpacing
    }

    /// Hauteur de l'édition de l'Aperçu : les cartes, la tuile « Ajouter » et les marges, sans dépasser la place
    /// (au-delà, l'édition défile).
    public static func overviewEditor(rows: [DrawerRow], availableHeight: CGFloat) -> CGFloat {
        let natural =
            DrawerLayout.height(of: rows) + (rows.isEmpty ? 0 : DrawerLayout.spacing) + editAddTile + 2 * editInset
        return min(natural, max(availableHeight, 0))
    }

    public static func timelineCard(rows: Int) -> CGFloat {
        let n = max(rows, 0)
        guard n > 0 else { return cardChrome + emptyRow }
        return cardChrome + CGFloat(n) * timelineRow + CGFloat(n - 1) * timelineSpacing
    }

    public static func sessionBlock(subagents: Int) -> CGFloat {
        sessionHead + sessionGap + sessionActivity + CGFloat(max(subagents, 0)) * (sessionGap + subagentRow)
    }

    /// Carte des agents pour des sessions affichées (leurs nombres de sous-agents), plus `hidden` sessions
    /// repliées en « + N autres ».
    public static func agentsCard(subagentCounts: [Int], hidden: Int = 0) -> CGFloat {
        guard !subagentCounts.isEmpty else { return cardChrome + emptyRow }
        let blocks = subagentCounts.reduce(CGFloat(0)) { $0 + sessionBlock(subagents: $1) }
        let gaps = CGFloat(subagentCounts.count - 1) * sessionSpacing
        return cardChrome + blocks + gaps + (hidden > 0 ? sessionSpacing + moreLine : 0)
    }

    /// Combien de sessions tiennent dans une carte de `maxHeight` (au moins une). Si toutes ne tiennent pas,
    /// la place de la ligne « + N autres » est réservée.
    public static func sessionsFitting(subagentCounts: [Int], maxHeight: CGFloat) -> Int {
        guard !subagentCounts.isEmpty else { return 0 }
        if agentsCard(subagentCounts: subagentCounts) <= maxHeight { return subagentCounts.count }
        var shown = subagentCounts.count - 1
        while shown > 1 {
            let counts = Array(subagentCounts.prefix(shown))
            if agentsCard(subagentCounts: counts, hidden: subagentCounts.count - shown) <= maxHeight { break }
            shown -= 1
        }
        return max(shown, 1)
    }

    public static func quotaCard(bars: Int) -> CGFloat {
        let n = max(bars, 1)
        return cardChrome + CGFloat(n) * quotaBar + CGFloat(n - 1) * quotaSpacing
    }
}
