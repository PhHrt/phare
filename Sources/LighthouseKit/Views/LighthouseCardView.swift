import LighthouseCore
import PhareCore
import PhareUI
import SwiftUI

/// Une carte de Lighthouse : le dessin de ce que `LHPlan` a choisi. Les hauteurs viennent de `LHSizing` ; les
/// lignes posent des hauteurs fixes égales à ces constantes.
struct LighthouseCardView: View {
    let card: LHCard
    /// Envoie un geste à Portal (boutons des propositions, des habitudes, de la question, ↶).
    var perform: GestureHandler = { _ in }
    /// Change de page du tiroir (la carte « À faire » mène aux échéances).
    var openPage: PageHandler = { _ in }
    /// Déplie ou replie un groupe de tâches de mails.
    var toggleGroup: GroupHandler = { _ in }
    /// Déplie ou replie le bandeau « Doublons ».
    var toggleDuplicates: @MainActor () -> Void = {}
    /// Passe au groupe de doublons précédent (−1) ou suivant (+1).
    var moveDuplicate: GroupMoveHandler = { _ in }
    /// Déplie ou replie le bandeau « Mails envoyés », et y passe d'un élément à l'autre.
    var toggleSent: @MainActor () -> Void = {}
    var moveSent: GroupMoveHandler = { _ in }
    @Environment(\.phareTheme) private var theme

    var body: some View {
        switch card.kind {
        case .next(let next):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) { NextView(next: next) }
        case .list(let items):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                // Une colonne de rond est réservée à toutes les lignes quand l'une d'elles en a un : les heures restent alignées.
                let rings = items.contains { if case .row(let r) = $0 { r.task?.actionable == true } else { false } }
                VStack(alignment: .leading, spacing: LHSizing.listSpacing) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        ItemView(item: item, reserveRing: rings, perform: perform, toggleGroup: toggleGroup)
                    }
                }
                .animation(.easeInOut(duration: 0.18), value: items)
            }
        case .stat(let value, let detail, let tone):
            if let page = card.opensPage {
                Button {
                    openPage(page)
                } label: {
                    statFrame(value: value, detail: detail, tone: tone).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                statFrame(value: value, detail: detail, tone: tone)
            }
        case .text(let text):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                Text(text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: LHSizing.textLine, alignment: .leading)
            }
        case .message(let title, let body):
            DrawerCardFrame(label: LocalizedStringKey(card.label)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 13, weight: .semibold)).frame(height: 16, alignment: .leading)
                    Text(body)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(3)
                        .frame(height: 45, alignment: .topLeading)
                }
            }
        case .proposal(let p):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                ProposalView(card: p, perform: perform)
            }
        case .habits(let h):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                HabitsView(card: h, perform: perform)
            }
        case .question(let q):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                QuestionView(card: q, perform: perform)
            }
        case .feedback(let line):
            FeedbackView(line: line, perform: perform)
        case .timeline(let timeline):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                TimelineView(timeline: timeline)
            }
        case .duplicates(let duplicates):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                DuplicatesView(card: duplicates, perform: perform, toggle: toggleDuplicates, move: moveDuplicate)
            }
        case .sent(let sent):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                SentView(card: sent, perform: perform, toggle: toggleSent, move: moveSent)
            }
        case .note(let text):
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.38))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension LighthouseCardView {
    /// Un grand chiffre et sa ligne de détail.
    fileprivate func statFrame(value: String, detail: String?, tone: LHTone) -> some View {
        DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Faisceau.color(tone, theme: theme))
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Le prochain rendez-vous : où on en est, l'heure en gros, le titre, le départ.
private struct NextView: View {
    let next: LHNext
    @Environment(\.phareTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.nextSpacing) {
            Text(next.status)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Faisceau.color(next.statusTone, theme: theme))
                .frame(height: LHSizing.statusLine, alignment: .leading)
            HStack(spacing: 12) {
                Text(next.time)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 0) {
                    Text(next.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    if let place = next.place {
                        Text(place).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.58)).lineLimit(1)
                    }
                }
            }
            .frame(height: LHSizing.mainRow, alignment: .leading)
            if let leave = next.leave {
                HStack(spacing: 6) {
                    Image(systemName: "figure.walk").font(.system(size: 12))
                    Text(leave).lineLimit(1)
                }
                .font(.system(size: 12.5))
                .foregroundStyle(next.leaveLate ? theme.late : .white.opacity(0.85))
                .frame(height: LHSizing.leaveRow, alignment: .leading)
            }
            if next.sheetReady {
                Text("Fiche prête")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.58))
                    .frame(height: LHSizing.sheetRow, alignment: .leading)
            }
        }
    }
}

/// Un élément d'une carte-liste.
private struct ItemView: View {
    let item: LHListItem
    /// Une colonne de rond est réservée (même sans rond sur cette ligne) : les heures restent alignées.
    var reserveRing = false
    var perform: GestureHandler = { _ in }
    var toggleGroup: GroupHandler = { _ in }
    @Environment(\.phareTheme) private var theme

    var body: some View {
        switch item {
        case .group(let group):
            Button {
                toggleGroup(group.key)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                        .rotationEffect(.degrees(group.expanded ? 90 : 0))
                        .frame(width: 18)
                    Text(group.source).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(group.count) tâches")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                .frame(height: LHSizing.rowLine)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(group.source)
            .accessibilityValue(group.expanded ? String(localized: "déplié") : String(localized: "replié"))
        case .header(let text, let tone):
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tone == .normal ? .white.opacity(0.7) : Faisceau.color(tone, theme: theme))
                .frame(height: LHSizing.headerLine, alignment: .leading)
        case .more(let text):
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.38))
                .frame(height: LHSizing.moreLine, alignment: .leading)
        case .row(let row):
            RowView(row: row, reserveRing: reserveRing, perform: perform)
        }
    }
}

/// Une ligne : le rond (cocher), puis le texte qui s'ouvre au clic ; clic droit : reporter, « pas pertinent ».
/// La hauteur reste celle de `LHSizing` : le rond tient dans la ligne.
private struct RowView: View {
    let row: LHRow
    let reserveRing: Bool
    let perform: GestureHandler
    @Environment(\.phareTheme) private var theme

    private static let ringSlot: CGFloat = 18

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            if let task = row.task, task.actionable {
                ring(task)
            } else if reserveRing {
                Color.clear.frame(width: Self.ringSlot, height: 1)
            }
            content
                .opacity(row.task?.done == true ? 0.45 : 1)
        }
        .frame(height: row.stacked ? LHSizing.stackedRowLine : LHSizing.rowLine, alignment: .top)
        .padding(.leading, row.indented ? 12 : 0)
        .contextMenu {
            if let task = row.task, task.actionable {
                Button("Demain") { perform(.postpone(taskID: task.id)) }
                if task.fromMail {
                    Button("Pas pertinent") { perform(.notRelevant(taskID: task.id)) }
                }
            }
        }
    }

    /// Le texte de la ligne, cliquable quand elle mène quelque part.
    @ViewBuilder
    private var content: some View {
        let body = row.stacked ? AnyView(stacked(row)) : AnyView(line(row))
        if let open = opening {
            Button(action: open) { body.contentShape(Rectangle()) }
                .buttonStyle(.plain)
        } else {
            body
        }
    }

    /// Ce que fait un clic sur la ligne : le mail ou le rappel d'une tâche, Calendrier pour un rendez-vous.
    private var opening: (() -> Void)? {
        if let task = row.task {
            guard let plan = LHItemOpening.plan(for: task) else { return nil }
            return { TaskOpener.open(plan) }
        }
        if row.isSchool {
            guard let plan = LHItemOpening.plan(mailLink: row.openLink) else { return nil }
            return { TaskOpener.open(plan) }
        }
        return row.opensCalendar ? { CalendarOpener.open() } : nil
    }

    private func ring(_ task: LHTaskRef) -> some View {
        Button {
            guard !task.done else { return }
            perform(.complete(taskID: task.id))
        } label: {
            ZStack {
                Circle().strokeBorder(.white.opacity(task.done ? 0 : 0.5), lineWidth: 1.2)
                if task.done {
                    Circle().fill(.white)
                    Image(systemName: "checkmark").font(.system(size: 7.5, weight: .heavy)).foregroundStyle(.black)
                }
            }
            .frame(width: 14, height: 14)
            .frame(width: Self.ringSlot, height: min(LHSizing.rowLine, 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(task.done ? "" : String(localized: "Marquer comme fait"))
        .accessibilityLabel(String(localized: "Marquer comme fait"))
    }

    private func stacked(_ row: LHRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.title).font(.system(size: 12.5)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            if let detail = row.detail {
                Text(detail).font(.system(size: 11)).foregroundStyle(Faisceau.color(row.detailTone, theme: theme))
            }
            Spacer(minLength: 0)
        }
        .frame(height: LHSizing.stackedRowLine, alignment: .topLeading)
    }

    private func line(_ row: LHRow) -> some View {
        HStack(spacing: 8) {
            if !row.time.isEmpty {
                // Une heure en gras ; un mot (« journée ») plus petit, comme un libellé secondaire, pour tenir
                // dans la même colonne étroite.
                let word = row.time.count > 5
                Text(row.time)
                    .font(.system(size: word ? 10.5 : 12.5, weight: word ? .regular : .bold))
                    .monospacedDigit()
                    .foregroundStyle(Faisceau.color(row.timeTone, theme: theme))
                    .lineLimit(1)
                    .frame(width: 38, alignment: .leading)
            }
            // Le titre passe avant un détail long (lieu, adresse) : c'est lui qu'on lit. Les mentions courtes (nom de
            // liste, « échéance ») gardent leur place entière.
            Text(row.title).font(.system(size: 12.5)).lineLimit(1).layoutPriority(2)
            Spacer(minLength: 4)
            if let detail = row.detail {
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Faisceau.color(row.detailTone, theme: theme))
                    .lineLimit(1)
                    .layoutPriority(detail.count <= 10 ? 3 : 0)
            }
            if let list = row.list { ListTag(name: list) }
        }
        .frame(height: LHSizing.rowLine)
    }
}

/// Pastille de couleur de la liste d'origine, seule (le nom est dans l'infobulle) : la place va au titre.
private struct ListTag: View {
    let name: String

    var body: some View {
        Circle().fill(Faisceau.listColor(name)).frame(width: 8, height: 8)
            .layoutPriority(3)
            .help(name)
            .accessibilityLabel(name)
    }
}
