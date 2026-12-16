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
    @Environment(\.phareTheme) private var theme

    var body: some View {
        switch card.kind {
        case .next(let next):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) { NextView(next: next) }
        case .list(let items):
            DrawerCardFrame(label: LocalizedStringKey(card.label), trailing: card.seen) {
                VStack(alignment: .leading, spacing: LHSizing.listSpacing) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in ItemView(item: item) }
                }
            }
        case .stat(let value, let detail, let tone):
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
    @Environment(\.phareTheme) private var theme

    var body: some View {
        switch item {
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
            if row.stacked {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title).font(.system(size: 12.5)).lineLimit(2).frame(
                        maxWidth: .infinity, alignment: .leading)
                    if let detail = row.detail {
                        Text(detail).font(.system(size: 11)).foregroundStyle(
                            Faisceau.color(row.detailTone, theme: theme))
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: LHSizing.stackedRowLine, alignment: .topLeading)
            } else if row.opensCalendar {
                Button {
                    CalendarOpener.open()
                } label: {
                    line(row).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                line(row)
            }
        }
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
