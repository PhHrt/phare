import PhareCore
import SwiftUI

/// Les cartes de chaque section du tiroir, construites depuis l'état de l'app. Chaque carte donne sa taille et sa
/// hauteur, calculée du contenu (`DrawerSizing`) ; `DrawerPages.merge` réunit les sections qui tiennent ensemble
/// et `DrawerLayout.pack` répartit les cartes de chaque page.
@MainActor
enum DrawerCards {
    private struct Section {
        let page: DrawerPageID
        let cards: [DrawerCard]
        var height: CGFloat { DrawerLayout.height(of: DrawerLayout.rows(of: cards.map(\.spec))) }
    }

    /// Hauteur du verre, la même pour toutes les pages : en-tête, marges et la hauteur commune du contenu
    /// (`DrawerPages.contentHeight` : 460 pt, ou la place de l'écran, `availableHeight`, si elle est plus petite).
    static func glassHeight(pages: [DrawerPageContent], availableHeight: CGFloat) -> CGFloat {
        DrawerView.chrome + (pages.isEmpty ? 0 : DrawerPages.contentHeight(available: availableHeight))
    }

    /// Pages qui existent : activées dans la mise en place, avec leur fonction dans le tiroir et activée.
    /// Sans aucune page, le tiroir ne s'ouvre pas au bord de l'écran.
    static func availablePages(island: IslandModel) -> [DrawerPageID] {
        island.drawerSetup.availablePages(
            isEnabled: FeatureSwitch.isEnabled,
            isExtraAvailable: { PhareHost.source(for: $0).map { !$0.isEmpty } ?? false })
    }

    /// Toutes les pages réelles, dans l'ordre choisi. Aperçu : les cartes choisies. Agents : la liste complète et
    /// le quota, sauf ce que l'aperçu montre déjà. Bibliothèque : étagère et presse-papiers du tiroir.
    /// Une page désactivée ne calcule rien.
    /// `screenHeight` : la place de l'écran ; les pages se calculent dans la hauteur commune qui en découle.
    static func pages(island: IslandModel, now: Date, availableHeight screenHeight: CGFloat, libraryContent: CGFloat)
        -> [DrawerPageContent]
    {
        let availableHeight = DrawerPages.contentHeight(available: screenHeight)
        let available = availablePages(island: island)
        var overview = (cards: [DrawerCard](), agentsListComplete: false, hasQuota: false)
        if available.contains(.overview) {
            overview = Self.overview(island, now: now, availableHeight: availableHeight)
        }
        var sections: [Section] = []
        for id in available {
            switch id {
            case .overview:
                sections.append(Section(page: .overview, cards: overview.cards))
            case .agents:
                sections.append(
                    Section(
                        page: .agents,
                        cards: agents(
                            island, now: now, availableHeight: availableHeight,
                            listShownInOverview: overview.agentsListComplete, quotaShownInOverview: overview.hasQuota)))
            case .library:
                sections.append(Section(page: .library, cards: library()))
            default:
                if let source = PhareHost.source(for: id) {
                    sections.append(
                        Section(page: id, cards: source.cards(availableHeight: availableHeight, now: now)))
                }
            }
        }
        sections = sections.filter { !$0.cards.isEmpty }
        let groups = DrawerPages.merge(
            sections: sections.map {
                DrawerSection(
                    page: $0.page, height: $0.height,
                    minHeight: $0.page == .library ? DrawerPages.libraryMinimum : $0.height,
                    exclusive: PhareHost.source(for: $0.page) != nil)
            },
            available: availableHeight)
        var result: [DrawerPageContent] = []
        for (g, group) in groups.enumerated() {
            let members = group.compactMap { page in sections.first { $0.page == page } }
            // Hauteur prise par les autres cartes : ce qui reste est pour la Bibliothèque.
            let others = members.filter { $0.page != .library }.flatMap(\.cards)
            let othersHeight = DrawerLayout.height(of: DrawerLayout.rows(of: others.map(\.spec)))
            let room = availableHeight - (others.isEmpty ? 0 : othersHeight + DrawerLayout.spacing)
            var cards: [DrawerCard] = []
            for (m, section) in members.enumerated() {
                for card in section.cards {
                    let height =
                        section.page == .library
                        ? DrawerPages.libraryHeight(content: libraryContent, room: room) : card.spec.height
                    cards.append(card.with(id: m * 100 + card.id, height: height))
                }
            }
            let byID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
            let packed = DrawerLayout.pack(cards.map(\.spec), availableHeight: availableHeight)
            for (i, rows) in packed.enumerated() {
                result.append(DrawerPageContent(sections: group, group: g, index: i, rows: rows, cards: byID))
            }
        }
        return result
    }

    // MARK: Aperçu

    /// Les cartes de l'Aperçu pour le mode édition : les mêmes que l'Aperçu, chacune avec sa carte d'origine.
    static func editingCards(island: IslandModel, now: Date, availableHeight: CGFloat) -> [DrawerCard] {
        overview(island, now: now, availableHeight: availableHeight, editing: true).cards
    }

    /// Les cartes de l'aperçu, dans l'ordre et à la taille choisis ; si la carte des agents montre toutes les
    /// sessions ; si le quota y a sa carte.
    private static func overview(_ island: IslandModel, now: Date, availableHeight: CGFloat, editing: Bool = false)
        -> (cards: [DrawerCard], agentsListComplete: Bool, hasQuota: Bool)
    {
        let stats = island.systemStats
        let small = DrawerSizing.smallCard
        var list: [DrawerCard] = []
        var agentsComplete = false
        var hasQuota = false
        var current: DrawerCardKind?
        func add(_ size: DrawerCardSize, _ height: CGFloat, _ content: () -> some View) {
            list.append(
                DrawerCard(spec: .init(id: list.count, size: size, height: height), kind: current, content: content))
        }

        let visible = island.drawerSetup.visibleOverviewCards(isEnabled: FeatureSwitch.isEnabled)
        // Deux cartes système ou plus : une seule rangée, à la place de la première (sauf en édition).
        let systemRow = SystemGrouping.items(visible.map(\.kind), editing: editing).compactMap {
            item -> [DrawerCardKind]? in
            if case .system(let kinds) = item { kinds } else { nil }
        }.first
        var systemPlaced = false
        for entry in visible {
            current = entry.kind
            if let systemRow, SystemGrouping.kinds.contains(entry.kind) {
                if !systemPlaced {
                    systemPlaced = true
                    current = nil
                    add(.wide, SystemGrouping.rowHeight) {
                        SystemRowCard(metrics: systemRow.map { systemMetric($0, island: island, stats: stats) })
                    }
                }
                continue
            }
            switch entry.kind {
            case .cpu:
                add(.small, small) {
                    StatCard(
                        label: "Processeur", value: percent(stats?.cpu), detail: nil,
                        ring: stats.map { ($0.cpu, SystemStatsRow.tint($0.cpu)) })
                }
            case .memory:
                add(.small, small) {
                    StatCard(
                        label: "Mémoire", value: percent(stats?.memory),
                        detail: stats.map { pressureLabel($0.pressure) },
                        ring: stats.map { ($0.memory, SystemStatsRow.tint($0.pressure)) })
                }
            case .battery:
                add(.small, small) { batteryCard(island.battery) }
            case .network:
                add(.small, small) { networkCard(stats?.network) }
            case .today:
                let items = DrawerTimeline.items(
                    events: island.todayEvents, flight: island.flight,
                    tasks: island.agendaTasks, now: now)
                add(.wide, DrawerSizing.timelineCard(rows: items.count)) { TodayCard(items: items, now: now) }
            case .agents:
                let (shown, hidden, height) = fitAgents(island.allAgentSessions, maxHeight: availableHeight)
                add(.wide, height) { AgentsCard(sessions: shown, hidden: hidden) }
                agentsComplete = hidden == 0
            case .quota:
                guard let usage = island.claudeUsage, let window = quotaWindows(usage).first else {
                    // Sans mesure, la carte n'a rien à montrer ; en édition, elle reste là pour pouvoir être retirée.
                    if editing { add(.small, small) { StatCard(label: "Quota Claude", value: "–", detail: nil) } }
                    continue
                }
                hasQuota = true
                if entry.size == .small {
                    add(.small, small) { quotaSmallCard(window.window, now: now) }
                } else {
                    let windows = quotaWindows(usage)
                    add(.wide, DrawerSizing.quotaCard(bars: windows.count)) { QuotaCard(windows: windows, now: now) }
                }
            case .shelf:
                add(.wide, DrawerSizing.shelfCard(files: island.shelfItems.count)) { ShelfOverviewCard() }
            case .clipboard:
                add(.wide, DrawerSizing.clipboardCard(items: island.clipboardItems.count)) {
                    ClipboardOverviewCard(now: now)
                }
            }
        }
        // Cartes qu'une édition ajoute en tête de l'Aperçu (pas en mode édition : on n'en retire pas).
        let extra =
            editing ? [] : PhareHost.sources.flatMap { $0.overviewCards(availableHeight: availableHeight, now: now) }
        if !extra.isEmpty {
            list =
                extra.enumerated().map { $1.with(id: $0, height: $1.spec.height) }
                + list.map { $0.with(id: $0.id + extra.count, height: $0.spec.height) }
        }
        return (list, agentsComplete, hasQuota)
    }

    /// Les fenêtres de quota connues : 5 heures, 7 jours.
    private static func quotaWindows(_ usage: ClaudeUsage) -> [(name: String, window: ClaudeUsage.Window)] {
        [("5 h", usage.fiveHour), ("7 j", usage.sevenDay)].compactMap { name, w in w.map { (name, $0) } }
    }

    /// Le quota en petite carte : la fenêtre de 5 heures (ou la première connue), en jauge ronde.
    private static func quotaSmallCard(_ w: ClaudeUsage.Window, now: Date) -> some View {
        StatCard(
            label: "Quota Claude", value: String(localized: "\(Int(w.percent.rounded())) %"),
            detail: ClaudeUsage.resetLabel(w.resetsAt, now: now),
            ring: (w.percent / 100, ClaudeUsageRow.tint(w.percent)))
    }

    /// Une métrique de la rangée « Système » : mêmes valeurs et mêmes couleurs d'état que les petites cartes.
    private static func systemMetric(_ kind: DrawerCardKind, island: IslandModel, stats: SystemStats?)
        -> SystemMetric
    {
        switch kind {
        case .cpu:
            return SystemMetric(
                label: "CPU", value: percent(stats?.cpu), ring: stats.map { ($0.cpu, SystemStatsRow.tint($0.cpu)) },
                symbol: "cpu")
        case .memory:
            return SystemMetric(
                label: "Mémoire", value: percent(stats?.memory),
                ring: stats.map { ($0.memory, SystemStatsRow.tint($0.pressure)) }, symbol: "memorychip")
        case .battery:
            guard let b = island.battery else {
                return SystemMetric(label: "Batterie", value: "–", symbol: "battery.0")
            }
            let tint: Color? = b.pluggedIn ? nil : b.percent <= 10 ? .red : b.percent <= 20 ? .orange : nil
            return SystemMetric(
                label: "Batterie", value: String(localized: "\(b.percent) %"), valueTint: tint,
                symbol: b.isCharging ? "battery.100.bolt" : "battery.100", symbolTint: b.isCharging ? .green : tint,
                symbolLevel: Double(b.percent) / 100)
        default:
            guard let q = stats?.network else { return SystemMetric(label: "Réseau", value: "–", symbol: "wifi") }
            let tint: Color? = q == .offline ? .red : q == .poor ? .orange : nil
            let symbol = networkSymbol(q)
            return SystemMetric(
                label: "Réseau", value: q.label, valueTint: tint, symbol: symbol.name, symbolTint: tint,
                symbolLevel: symbol.variable)
        }
    }

    private static func percent(_ value: Double?) -> String {
        value.map { String(localized: "\(Int(($0 * 100).rounded())) %") } ?? "–"
    }

    private static func pressureLabel(_ p: SystemStats.MemoryPressure) -> String {
        switch p {
        case .normal: String(localized: "Pression normale")
        case .warning: String(localized: "Pression élevée")
        case .critical: String(localized: "Pression critique")
        }
    }

    private static func batteryCard(_ battery: BatteryState?) -> some View {
        guard let b = battery else {
            return StatCard(label: "Batterie", value: "–", detail: String(localized: "Pas de batterie"))
        }
        let detail =
            b.isCharging
            ? String(localized: "en charge")
            : b.pluggedIn ? String(localized: "sur secteur") : String(localized: "sur batterie")
        let tint: Color? = b.pluggedIn ? nil : b.percent <= 10 ? .red : b.percent <= 20 ? .orange : nil
        return StatCard(
            label: "Batterie", value: String(localized: "\(b.percent) %"), detail: detail,
            valueTint: tint, detailTint: b.isCharging ? .green : nil)
    }

    private static func networkCard(_ quality: NetworkQuality?) -> some View {
        guard let q = quality else { return StatCard(label: "Réseau", value: "–", detail: nil) }
        // Le mot dit déjà « Filaire » ou « Hors ligne » : le Wi-Fi n'est nommé que pour un signal sans fil.
        let wireless = q != .wired && q != .offline
        return StatCard(
            label: "Réseau", value: q.label, detail: wireless ? String(localized: "Wi-Fi") : nil,
            valueTint: q == .offline ? .red : q == .poor ? .orange : nil,
            symbol: networkSymbol(q))
    }

    private static func networkSymbol(_ q: NetworkQuality) -> (name: String, variable: Double?) {
        switch q {
        case .wired: ("cable.connector", nil)
        case .offline: ("wifi.slash", nil)
        default: ("wifi", Double(q.bars) / 3)
        }
    }

    // MARK: Agents

    /// Sessions qui tiennent dans une carte de `maxHeight`, celles qui restent, et la hauteur de la carte.
    private static func fitAgents(_ sessions: [AgentSession], maxHeight: CGFloat) -> ([AgentSession], Int, CGFloat) {
        let counts = sessions.map(\.subagents.count)
        let n = DrawerSizing.sessionsFitting(subagentCounts: counts, maxHeight: maxHeight)
        let hidden = sessions.count - n
        return (
            Array(sessions.prefix(n)), hidden,
            DrawerSizing.agentsCard(subagentCounts: Array(counts.prefix(n)), hidden: hidden)
        )
    }

    /// La liste des sessions, sauf si l'aperçu la montre déjà en entier (la même carte deux fois n'apporte rien) ;
    /// puis le quota, sauf si l'aperçu a sa carte.
    private static func agents(
        _ island: IslandModel, now: Date, availableHeight: CGFloat,
        listShownInOverview: Bool, quotaShownInOverview: Bool
    ) -> [DrawerCard] {
        var list: [DrawerCard] = []
        if !listShownInOverview {
            let (shown, hidden, height) = fitAgents(island.allAgentSessions, maxHeight: availableHeight)
            list.append(
                DrawerCard(spec: .init(id: 0, size: .wide, height: height)) {
                    AgentsCard(sessions: shown, hidden: hidden, label: "Sessions")
                })
        }
        if !quotaShownInOverview, let usage = island.claudeUsage {
            let windows = quotaWindows(usage)
            if !windows.isEmpty {
                list.append(
                    DrawerCard(spec: .init(id: 1, size: .wide, height: DrawerSizing.quotaCard(bars: windows.count))) {
                        QuotaCard(windows: windows, now: now)
                    })
            }
        }
        return list
    }

    // MARK: Bibliothèque

    /// Une « carte » large qui défile à l'intérieur (recherche, étagère, presse-papiers) ; sa hauteur est
    /// décidée à l'assemblage de la page.
    private static func library() -> [DrawerCard] {
        [DrawerCard(spec: .init(id: 0, size: .wide, height: DrawerPages.libraryMinimum)) { DrawerLibraryView() }]
    }
}

// MARK: - Vues des cartes

/// Petite carte : libellé, grand chiffre (ou mot), ligne de détail en gris ; une jauge ronde ou un symbole en haut à droite.
private struct StatCard: View {
    let label: LocalizedStringKey
    let value: String
    let detail: String?
    var valueTint: Color?
    var detailTint: Color?
    var ring: (value: Double, tint: Color)?
    var symbol: (name: String, variable: Double?)?

    var body: some View {
        DrawerCardFrame(label: label) {
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(valueTint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(detailTint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if let ring {
                RingGauge(value: ring.value, tint: ring.tint).frame(width: 20, height: 20).padding(11)
            } else if let symbol {
                Image(systemName: symbol.name, variableValue: symbol.variable)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(12)
            }
        }
    }
}

/// Une colonne de la rangée « Système ».
private struct SystemMetric {
    let label: LocalizedStringKey
    let value: String
    var valueTint: Color?
    var ring: (value: Double, tint: Color)?
    var symbol: String
    var symbolTint: Color?
    var symbolLevel: Double?

    init(
        label: LocalizedStringKey, value: String, valueTint: Color? = nil, ring: (value: Double, tint: Color)? = nil,
        symbol: String, symbolTint: Color? = nil, symbolLevel: Double? = nil
    ) {
        self.label = label
        self.value = value
        self.valueTint = valueTint
        self.ring = ring
        self.symbol = symbol
        self.symbolTint = symbolTint
        self.symbolLevel = symbolLevel
    }
}

/// Carte large « Système » : processeur, mémoire, batterie et réseau en mini-colonnes (anneau ou icône, valeur, libellé).
private struct SystemRowCard: View {
    let metrics: [SystemMetric]

    var body: some View {
        DrawerCardFrame(label: "Système") {
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(metrics.enumerated()), id: \.offset) { _, m in column(m) }
            }
        }
    }

    private func column(_ m: SystemMetric) -> some View {
        VStack(spacing: 2) {
            Group {
                if let ring = m.ring {
                    RingGauge(value: ring.value, tint: ring.tint, lineWidth: 2.5)
                } else {
                    Image(systemName: m.symbol, variableValue: m.symbolLevel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(m.symbolTint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
                }
            }
            .frame(width: 20, height: 20)
            Text(m.value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(m.valueTint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(m.label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Petite jauge ronde, sans texte.
/// Le reste de la journée : heure en gras, titre, et ce qui mérite une marque (en cours, avis du vol).
private struct TodayCard: View {
    @Environment(\.phareTheme) private var theme
    let items: [DrawerTimelineItem]
    let now: Date

    var body: some View {
        DrawerCardFrame(label: "Aujourd'hui") {
            if items.isEmpty {
                Text("Rien d'autre aujourd'hui")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .frame(height: DrawerSizing.emptyRow, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: DrawerSizing.timelineSpacing) {
                    ForEach(items) { row($0) }
                }
            }
        }
    }

    private func row(_ item: DrawerTimelineItem) -> some View {
        HStack(spacing: 8) {
            Text(Agenda.clock(item.time, calendar: .current))
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .frame(width: 38, alignment: .leading)
            switch item {
            case .event(let e, let inProgress):
                Text(e.title).font(.system(size: 12.5)).lineLimit(1)
                Spacer(minLength: 4)
                if inProgress {
                    Text("en cours").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(theme.inProgress)
                }
            case .flight(let f):
                Text(String(localized: "Vol \(f.aerodrome)")).font(.system(size: 12.5)).lineLimit(1)
                Spacer(minLength: 4)
                Circle().fill(FlightWeatherRow.tint(f.briefing?.verdict)).frame(width: 7, height: 7)
                    .help(FlightWeatherRow.tooltip(f))
            case .reminder(let t):
                Text(t.title).font(.system(size: 12.5)).lineLimit(1)
                Spacer(minLength: 4)
                Text("rappel").font(.system(size: 10.5)).foregroundStyle(.tertiary)
            }
        }
        .frame(height: DrawerSizing.timelineRow)
    }
}

/// Une ligne par session (pastille, agent, projet, activité) et ses sous-agents en retrait ; un clic ramène à la session.
private struct AgentsCard: View {
    @Environment(IslandModel.self) private var island
    let sessions: [AgentSession]
    let hidden: Int
    /// « Agents » dans l'Aperçu ; sur la page Agents, qui porte déjà ce nom, la carte s'appelle autrement.
    var label: LocalizedStringKey = "Agents"

    var body: some View {
        DrawerCardFrame(label: label) {
            if sessions.isEmpty {
                Text("Aucun agent en cours")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .frame(height: DrawerSizing.emptyRow, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: DrawerSizing.sessionSpacing) {
                    ForEach(sessions) { session in
                        Button {
                            island.jumpToSession(session)
                        } label: {
                            block(session)
                        }
                        .buttonStyle(.plain)
                        .help(AgentActivityRow.help(for: session))
                    }
                    if hidden > 0 {
                        Text(DrawerText.more(hidden))
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .frame(height: DrawerSizing.moreLine)
                    }
                }
            }
        }
    }

    private func block(_ s: AgentSession) -> some View {
        VStack(alignment: .leading, spacing: DrawerSizing.sessionGap) {
            HStack(spacing: 6) {
                AgentDot(kind: s.agent, size: 7)
                Text(s.agent.name).font(.system(size: 12, weight: .semibold))
                if let project = s.activity.project {
                    Text(project).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(height: DrawerSizing.sessionHead)
            Text(s.activity.text)
                .font(.system(size: 11.5))
                .foregroundStyle(s.activity.phase == .waiting ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(height: DrawerSizing.sessionActivity, alignment: .leading)
            ForEach(s.subagents) { sub in
                Text("↳ \(sub.name)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .padding(.leading, 13)
                    .frame(height: DrawerSizing.subagentRow, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Quota de l'abonnement Claude : une barre par fenêtre, avec le pourcentage et l'heure de remise à zéro.
private struct QuotaCard: View {
    let windows: [(name: String, window: ClaudeUsage.Window)]
    let now: Date

    var body: some View {
        DrawerCardFrame(label: "Quota Claude") {
            VStack(alignment: .leading, spacing: DrawerSizing.quotaSpacing) {
                ForEach(windows, id: \.name) { name, w in
                    let tint = ClaudeUsageRow.tint(w.percent)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(name).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                            Text(String(localized: "\(Int(w.percent.rounded())) %"))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(tint)
                            Spacer(minLength: 4)
                            Text(ClaudeUsage.resetLabel(w.resetsAt, now: now))
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        .frame(height: 14)
                        GeometryReader { geo in
                            Capsule().fill(.white.opacity(0.12))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(tint).frame(width: geo.size.width * w.percent / 100)
                                }
                        }
                        .frame(height: 5)
                    }
                }
            }
        }
    }
}
