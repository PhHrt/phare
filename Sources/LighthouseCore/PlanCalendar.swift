import CoreGraphics
import Foundation
import PhareCore

/// Un bloc de la frise : un rendez-vous ou un bloc de Portal, à sa place et à sa taille.
public struct LHTimeBlock: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var place: String?
    public var timeText: String
    public var y: CGFloat
    public var height: CGFloat
    /// Colonne et nombre de colonnes quand plusieurs blocs se chevauchent.
    public var column: Int
    public var columns: Int
    /// Un bloc posé par Portal (fond plus léger qu'un vrai rendez-vous).
    public var isPortalBlock: Bool
    public var opensCalendar: Bool
}

/// Une échéance à heure fixe : un petit repère sur la ligne de son heure.
public struct LHTimeMark: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var timeText: String
    public var y: CGFloat
    /// La tâche derrière le repère : le toucher l'ouvre.
    public var task: LHTaskRef?
}

/// Une graduation de la frise (« 16:00 »).
public struct LHHourTick: Equatable, Sendable {
    public var text: String
    public var y: CGFloat
}

/// Une plage d'heures vides resserrée : un repère discret à la place de ses heures.
public struct LHTimeGap: Equatable, Sendable {
    public var text: String
    public var y: CGFloat
    public var height: CGFloat
}

/// La frise du jour : de l'heure courante au dernier élément (au moins 21 h), les journées entières en bandeau.
/// Les plages vides de plus de 2 h sont resserrées (`gaps`) : l'échelle n'est pas linéaire.
public struct LHTimeline: Equatable, Sendable {
    public var banner: [String]
    public var ticks: [LHHourTick]
    public var gaps: [LHTimeGap] = []
    public var blocks: [LHTimeBlock]
    public var marks: [LHTimeMark]
    /// La ligne « maintenant » (nil sans frise).
    public var nowY: CGFloat?
    public var hourHeight: CGFloat
    /// Hauteur de l'échelle : les heures gardées et les plages resserrées (sans la marge du haut).
    public var bodyHeight: CGFloat

    /// Bandeau, écart, marge (qui dégage la première heure du libellé de la carte), puis la frise ; sans frise
    /// (que des journées entières), le bandeau seul.
    public var contentHeight: CGFloat {
        let bannerHeight = CGFloat(banner.count) * LHSizing.bannerLine
        guard bodyHeight > 0 else { return bannerHeight }
        return bannerHeight + (banner.isEmpty ? 0 : LHSizing.bannerGap) + LHSizing.friezeInset + bodyHeight
    }
}

extension LHPlan {
    /// Nombre de jours listés après aujourd'hui.
    public static let calendarDays = 6
    /// La frise va au moins jusqu'à cette heure.
    static let timelineMinEndHour = 21
    static let hourHeightRange: ClosedRange<CGFloat> = 16...36
    /// Une plage vide de plus de ce nombre d'heures est resserrée.
    static let collapseAfterHours = 2
    /// Hauteur d'une plage resserrée.
    static let gapHeight: CGFloat = 18
    static let bannerMaxLines = 3
    static let calendarGap = DrawerLayout.spacing
    /// Hauteur d'une carte-liste réduite à un en-tête, une ligne et « + N autres ».
    static let minListHeight =
        LHSizing.chrome + LHSizing.headerLine + LHSizing.rowLine + LHSizing.moreLine + 2 * LHSizing.listSpacing

    // MARK: La page

    /// Cartes de la page « Calendrier » : aujourd'hui en frise, puis les six jours suivants en liste compacte,
    /// le tout dans `availableHeight`. Sans photo : rien ; avec un Portal qui n'envoie pas le calendrier : rien non plus.
    public static func calendar(_ c: Context) -> [LHCard] { withFeedback(c, calendarCards) }

    private static func calendarCards(_ c: Context) -> [LHCard] {
        if let states = stateCards(c) { return states }
        guard let snapshot = c.snapshot, let feed = snapshot.calendar else { return [] }
        let seen = c.seen
        let cal = c.calendar
        let masking = c.privacy.maskReason != nil
        let layout = CalendarLayout(now: c.now, calendar: cal)
        let hidden = masking ? feed.items.filter { $0.isSensitive && layout.appears($0) }.count : 0
        let items = feed.items.filter { !(masking && $0.isSensitive) }

        var notes = footerNotes(c)
        if hidden > 0 {
            let why =
                c.privacy.maskReason == .screenSharing
                ? String(localized: "pendant le partage d'écran") : String(localized: "en mode discret")
            let text =
                hidden == 1
                ? String(localized: "1 élément masqué \(why)") : String(localized: "\(hidden) éléments masqués \(why)")
            notes.insert(LHCard(label: "", kind: .note(text)), at: 0)
        }
        let notesHeight = notes.reduce(CGFloat(0)) { $0 + calendarGap + $1.height }
        let room = c.availableHeight - notesHeight

        // Le second fuseau (« Paris 08:12 (−7 h) ») à droite du libellé de la première carte, avec « vu à… » s'il y a lieu.
        let zoneText = feed.secondZone?.headerText(now: c.now, local: cal.timeZone)
        let headNote = [zoneText, seen].compactMap { $0 }.joined(separator: " · ")
        let head = headNote.isEmpty ? nil : headNote

        let upcoming = upcomingItems(items, layout: layout, c: c)
        let minList = minListHeight
        let frameRoom = upcoming.isEmpty ? room : room - calendarGap - max(minList, room * 0.4)

        var cards: [LHCard] = []
        let today = layout.todayItems(items)
        if let timeline = timeline(today, layout: layout, maxHeight: frameRoom - LHSizing.chrome, context: c) {
            cards.append(LHCard(label: String(localized: "Aujourd'hui"), seen: head, kind: .timeline(timeline)))
        } else if upcoming.isEmpty {
            cards.append(
                LHCard(
                    label: String(localized: "7 prochains jours"), seen: head,
                    kind: .text(String(localized: "Rien à l'agenda ces sept jours."))))
        } else {
            cards.append(
                LHCard(
                    label: String(localized: "Aujourd'hui"), seen: head,
                    kind: .text(String(localized: "Rien d'autre aujourd'hui."))))
        }
        if !upcoming.isEmpty {
            let listRoom = room - cards[0].height - calendarGap
            cards.append(
                LHCard(
                    label: String(localized: "À venir"), seen: seen,
                    kind: .list(fit(upcoming, maxHeight: listRoom))))
        }
        return cards + notes
    }

    // MARK: Frise

    /// La frise d'aujourd'hui, ou nil quand il n'y a rien à montrer (plus rien aujourd'hui).
    /// `maxHeight` : la place du contenu de la carte ; l'échelle des heures s'y adapte (16 à 32 pt l'heure).
    static func timeline(
        _ today: CalendarLayout.Today, layout: CalendarLayout, maxHeight: CGFloat, context: Context
    ) -> LHTimeline? {
        var banner = today.allDay.map(\.title)
        if banner.count > bannerMaxLines {
            let more = banner.count - (bannerMaxLines - 1)
            banner = Array(banner.prefix(bannerMaxLines - 1)) + [DrawerText.more(more)]
        }
        let bannerHeight = CGFloat(banner.count) * LHSizing.bannerLine
        guard !today.timed.isEmpty else {
            return banner.isEmpty
                ? nil
                : LHTimeline(
                    banner: banner, ticks: [], blocks: [], marks: [], nowY: nil, hourHeight: 0, bodyHeight: 0)
        }
        let cal = layout.calendar
        let start = layout.windowStart
        let lastEnd = today.timed.map { layout.visibleEnd($0) }.max() ?? start
        let evening = cal.date(bySettingHour: timelineMinEndHour, minute: 0, second: 0, of: layout.dayStart) ?? start
        var end = max(lastEnd, evening, start.addingTimeInterval(2 * 3600))
        if let hourEnd = cal.dateInterval(of: .hour, for: end), hourEnd.start < end { end = hourEnd.end }
        end = min(end, layout.dayEnd)
        let hours = max(Int(((end.timeIntervalSince(start)) / 3600).rounded(.up)), 1)

        // Plages vides : tout ce qui sépare deux éléments (ou l'heure de départ et le premier, ou le dernier et la
        // fin de la frise) et dure plus de 2 heures, même si elle ne commence pas sur une heure pile. L'heure de
        // départ (la ligne « maintenant ») est toujours gardée.
        let busy = today.timed.map { item -> (Double, Double) in
            let from = layout.visibleStart(item).timeIntervalSince(start) / 3600
            return (from, max(layout.visibleEnd(item).timeIntervalSince(start) / 3600, from))
        }
        let found = emptyRuns(busy: busy, hours: hours, longerThan: collapseAfterHours)
        let runs = found.map(\.range)
        let collapsedHours = runs.reduce(0) { $0 + $1.count }
        let keptHours = hours - collapsedHours

        let gap = banner.isEmpty ? 0 : LHSizing.bannerGap
        let gapsHeight = CGFloat(runs.count) * gapHeight
        let fitting =
            (maxHeight - bannerHeight - gap - LHSizing.friezeInset - gapsHeight) / CGFloat(max(keptHours, 1))
        let hourHeight = min(max(fitting, hourHeightRange.lowerBound), hourHeightRange.upperBound)
        let body = hourHeight * CGFloat(keptHours) + gapsHeight

        // Début (en y) de chaque heure, puis de la fin : une heure resserrée se partage la hauteur de sa plage.
        var boundary = [CGFloat](repeating: 0, count: hours + 1)
        var cursor: CGFloat = 0
        var i = 0
        while i < hours {
            if let run = runs.first(where: { $0.lowerBound == i }) {
                for k in 0..<run.count { boundary[i + k] = cursor + gapHeight * CGFloat(k) / CGFloat(run.count) }
                cursor += gapHeight
                i += run.count
            } else {
                boundary[i] = cursor
                cursor += hourHeight
                i += 1
            }
        }
        boundary[hours] = body
        func y(_ d: Date) -> CGFloat {
            let x = max(d.timeIntervalSince(start) / 3600, 0)
            let h = min(Int(x), hours - 1)
            let frac = CGFloat(min(x - Double(h), 1))
            return boundary[h] + frac * (boundary[h + 1] - boundary[h])
        }

        let ticks = (0..<hours).compactMap { i -> LHHourTick? in
            guard !runs.contains(where: { $0.contains(i) }) else { return nil }
            let t = cal.date(byAdding: .hour, value: i, to: start) ?? start
            return LHHourTick(text: Agenda.clock(t, calendar: cal), y: boundary[i])
        }
        let gaps = found.map {
            LHTimeGap(
                text: String(localized: "\(LHFormat.duration(minutes: Int($0.empty.rounded()) * 60)) libres"),
                y: boundary[$0.range.lowerBound], height: gapHeight)
        }
        let spans = today.timed.filter { $0.kind != .deadline }
        let placed = columns(of: spans.map { (layout.visibleStart($0), layout.visibleEnd($0)) })
        let blocks = zip(spans, placed).map { item, slot -> LHTimeBlock in
            let top = min(y(layout.visibleStart(item)), body - 1)
            let height = min(max(y(layout.visibleEnd(item)) - top, LHSizing.minBlock), body - top)
            return LHTimeBlock(
                id: item.id, title: item.title, place: item.place.isEmpty ? nil : item.place,
                timeText: Agenda.clock(item.start, calendar: cal), y: top, height: height, column: slot.column,
                columns: slot.columns, isPortalBlock: item.kind == .block, opensCalendar: true)
        }
        let marks = today.timed.filter { $0.kind == .deadline }.map {
            LHTimeMark(
                id: $0.id, title: $0.title, timeText: Agenda.clock($0.start, calendar: cal),
                y: min(y($0.start), body), task: deadlineTask($0, context))
        }
        return LHTimeline(
            banner: banner, ticks: ticks, gaps: gaps, blocks: blocks, marks: marks,
            nowY: min(max(y(layout.now), 0), body), hourHeight: hourHeight, bodyHeight: body)
    }

    /// Les plages vides de plus de `limit` heures, en heures depuis le début de la frise (`busy` : intervalles pris,
    /// la première heure toujours prise). Chacune donne les heures pleines qu'elle contient (celles-là se resserrent ;
    /// les bouts avant et après une heure pile restent à l'échelle) et sa durée réelle.
    static func emptyRuns(busy: [(Double, Double)], hours: Int, longerThan limit: Int) -> [(
        range: Range<Int>, empty: Double
    )] {
        var result: [(range: Range<Int>, empty: Double)] = []
        func consider(_ from: Double, _ to: Double) {
            guard to - from > Double(limit) else { return }
            let lo = Int((from - 1e-9).rounded(.up)), hi = Int((to + 1e-9).rounded(.down))
            if hi > lo { result.append((lo..<hi, to - from)) }
        }
        var cursor = 1.0
        for (s, e) in ([(0.0, 1.0)] + busy).sorted(by: { $0.0 < $1.0 }) {
            if s > cursor { consider(cursor, s) }
            cursor = max(cursor, e)
        }
        consider(cursor, Double(hours))
        return result
    }

    /// Répartit des intervalles en colonnes : ceux qui se chevauchent (en chaîne) se partagent la largeur.
    static func columns(of spans: [(Date, Date)]) -> [(column: Int, columns: Int)] {
        let order = spans.indices.sorted { spans[$0].0 != spans[$1].0 ? spans[$0].0 < spans[$1].0 : $0 < $1 }
        var result = [(column: Int, columns: Int)](repeating: (0, 1), count: spans.count)
        var cluster: [Int] = []
        var clusterEnd = Date.distantPast
        var columnEnds: [Date] = []
        func close() {
            for i in cluster { result[i].columns = columnEnds.count }
            cluster = []
            columnEnds = []
        }
        for i in order {
            let (s, e) = spans[i]
            if !cluster.isEmpty, s >= clusterEnd { close() }
            let free = columnEnds.firstIndex { $0 <= s } ?? columnEnds.count
            if free == columnEnds.count { columnEnds.append(e) } else { columnEnds[free] = e }
            result[i].column = free
            cluster.append(i)
            clusterEnd = max(clusterEnd, e)
        }
        close()
        return result
    }

    // MARK: Les jours suivants

    /// Les jours suivants en en-têtes de jour et lignes ; jour sans rien : omis.
    static func upcomingItems(_ items: [LHCalendarItem], layout: CalendarLayout, c: Context) -> [LHListItem] {
        var result: [LHListItem] = []
        for (day, dayItems) in layout.upcoming(items) {
            result.append(
                .header(
                    LHFormat.shortDayLabel(day, now: c.now, calendar: c.calendar, locale: c.locale), tone: .normal))
            result += dayItems.map { .row(upcomingRow($0, c)) }
        }
        return result
    }

    static func upcomingRow(_ item: LHCalendarItem, _ c: Context) -> LHRow {
        if item.isAllDay {
            let first = c.calendar.startOfDay(for: item.start)
            let last = item.lastDay(c.calendar)
            let range =
                last > first
                ? "\(LHFormat.shortWeekdayDay(item.start, calendar: c.calendar, locale: c.locale)) → \(LHFormat.dayMonth(last, calendar: c.calendar, locale: c.locale))"
                : String(localized: "Journée")
            return LHRow(
                title: item.title, detail: range, opensCalendar: item.kind != .deadline,
                task: item.kind == .deadline ? deadlineTask(item, c) : nil)
        }
        let time = Agenda.clock(item.start, calendar: c.calendar)
        if item.kind == .deadline {
            return LHRow(
                time: time, title: item.title, detail: String(localized: "échéance"), opensCalendar: false,
                task: deadlineTask(item, c))
        }
        return LHRow(
            time: time, title: item.title, detail: item.place.isEmpty ? nil : item.place, opensCalendar: true)
    }

    /// Une échéance du calendrier : son identifiant est celui de la tâche.
    static func deadlineTask(_ item: LHCalendarItem, _ c: Context) -> LHTaskRef? {
        taskRef(id: item.id, mailLink: nil, fromMail: false, c)
    }

    /// Ce qui tient dans `maxHeight` ; le reste devient « + N autres » (au moins un jour et sa première ligne).
    static func fit(_ items: [LHListItem], maxHeight: CGFloat) -> [LHListItem] {
        let room = max(maxHeight - LHSizing.chrome, 0)
        if LHSizing.listHeight(items) <= room { return items }
        func candidate(_ n: Int) -> [LHListItem] {
            var shown = Array(items.prefix(n))
            while let last = shown.last, last.isOrphanable { shown.removeLast() }
            let hidden = items[shown.count...].reduce(0) { $0 + $1.hiddenTasks }
            return shown + [.more(DrawerText.more(hidden))]
        }
        var n = items.count - 1
        while n > 2, LHSizing.listHeight(candidate(n)) > room { n -= 1 }
        return candidate(n)
    }
}

/// Les jours et la fenêtre de la page : ce qui est « aujourd'hui », ce qui est « les jours suivants ».
struct CalendarLayout {
    let now: Date
    let calendar: Calendar
    let dayStart: Date
    let dayEnd: Date
    /// Début de la frise : l'heure courante, arrondie à l'heure.
    let windowStart: Date

    init(now: Date, calendar: Calendar) {
        self.now = now
        self.calendar = calendar
        dayStart = calendar.startOfDay(for: now)
        dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now.addingTimeInterval(86400)
        windowStart = calendar.dateInterval(of: .hour, for: now)?.start ?? now
    }

    struct Today {
        var allDay: [LHCalendarItem]
        var timed: [LHCalendarItem]
    }

    /// Fin d'un élément d'une heure : une échéance n'a pas de fin, on lui compte une demi-heure.
    func visibleEnd(_ item: LHCalendarItem) -> Date {
        min(item.end.map { max($0, item.start) } ?? item.start.addingTimeInterval(1800), dayEnd)
    }

    func visibleStart(_ item: LHCalendarItem) -> Date { max(item.start, windowStart) }

    private func coversToday(_ item: LHCalendarItem) -> Bool {
        calendar.startOfDay(for: item.start) <= dayStart && item.lastDay(calendar) >= dayStart
    }

    /// Aujourd'hui : les journées entières qui couvrent le jour, et ce qui reste d'heures à partir de la frise.
    func todayItems(_ items: [LHCalendarItem]) -> Today {
        let allDay = items.filter { $0.isAllDay && coversToday($0) }
        let timed = items.filter { item in
            guard !item.isAllDay else { return false }
            if item.kind == .deadline { return item.start >= windowStart && item.start < dayEnd }
            return item.start < dayEnd && visibleEnd(item) > windowStart
        }.sorted { $0.start < $1.start }
        return Today(allDay: allDay, timed: timed)
    }

    /// Les jours 1 à 6 après aujourd'hui, avec leurs éléments dans l'ordre : journées entières, puis heures.
    /// Une journée entière de plusieurs jours n'apparaît qu'une fois, au premier jour visible ; celle qui couvre déjà
    /// aujourd'hui est dans le bandeau et n'est pas répétée.
    func upcoming(_ items: [LHCalendarItem]) -> [(Date, [LHCalendarItem])] {
        var result: [(Date, [LHCalendarItem])] = []
        for offset in 1...LHPlan.calendarDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: dayStart),
                let next = calendar.date(byAdding: .day, value: 1, to: day)
            else { continue }
            let onDay = items.filter { item in
                if item.isAllDay { return calendar.startOfDay(for: item.start) == day }
                return item.start >= day && item.start < next
            }
            let sorted = onDay.sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                return $0.start < $1.start
            }
            if !sorted.isEmpty { result.append((day, sorted)) }
        }
        return result
    }

    /// L'élément se montre quelque part sur la page (sert à compter ce que la discrétion masque).
    func appears(_ item: LHCalendarItem) -> Bool {
        let today = todayItems([item])
        return !today.allDay.isEmpty || !today.timed.isEmpty || !upcoming([item]).isEmpty
    }
}

extension LHFormat {
    /// « Demain », sinon « Ven. 18 ».
    public static func shortDayLabel(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current)
        -> String
    {
        let offset =
            calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day
            ?? 0
        switch offset {
        case 0: return String(localized: "Aujourd'hui")
        case 1: return String(localized: "Demain")
        default: return shortWeekdayDay(day, calendar: calendar, locale: locale)
        }
    }

    /// « Ven. 18 ».
    public static func shortWeekdayDay(_ day: Date, calendar: Calendar = .current, locale: Locale = .current) -> String
    {
        formatted(day, template: "EEEd", calendar: calendar, locale: locale)
    }

    /// « 3 janv. ».
    public static func dayMonth(_ day: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        formatted(day, template: "dMMM", calendar: calendar, locale: locale)
    }

    private static func formatted(_ day: Date, template: String, calendar: Calendar, locale: Locale) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate(template)
        let text = f.string(from: day)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
