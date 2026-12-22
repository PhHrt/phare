import LighthouseCore
import PhareCore
import PhareUI
import SwiftUI

/// Le bandeau « Mails envoyés » : une ligne qui déplie, un à un, ce que Portal a tiré des mails envoyés.
/// Les hauteurs sont celles de `LHSizing` / `LHSentCard`.
struct SentView: View {
    let card: LHSentCard
    let perform: GestureHandler
    let toggle: @MainActor () -> Void
    let move: GroupMoveHandler

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.duplicateSpacing) {
            BannerTitle(title: card.title, expanded: card.expanded, toggle: toggle)
            if card.expanded, let item = card.item {
                SentItemView(item: item, card: card, perform: perform, move: move)
            }
        }
        // Le cadre annoncé à `LHSizing` : rien ne déborde (zones de clic et hauteur de la page restent justes).
        .frame(height: card.contentHeight, alignment: .top)
        .clipped()
        .animation(.easeInOut(duration: 0.18), value: card)
    }
}

/// Un élément : étiquette et ancienneté, deux lignes (qui ouvrent le mail), les boutons en bas.
private struct SentItemView: View {
    let item: LHSentItemCard
    let card: LHSentCard
    let perform: GestureHandler
    let move: GroupMoveHandler
    @Environment(\.phareTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.duplicateSpacing) {
            HStack(spacing: 6) {
                Text(item.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(item.quiet ? .white.opacity(0.5) : Faisceau.color(.soon, theme: theme))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let age = item.age {
                    Text(age).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
            }
            .frame(height: LHSizing.headerLine)
            text
            // les boutons restent au même endroit d'un élément à l'autre
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(Array(item.actions.enumerated()), id: \.offset) { _, action in
                    BannerButton(label: action.label, prominent: action.prominent, disabled: item.busy) {
                        perform(action.request)
                    }
                }
                if item.busy { ProgressView().controlSize(.small).scaleEffect(0.7) }
                Spacer(minLength: 0)
                BannerArrow(
                    symbol: "chevron.left", label: String(localized: "Élément précédent"), enabled: card.hasPrevious
                ) { move(-1) }
                Text(card.position).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.58))
                BannerArrow(
                    symbol: "chevron.right", label: String(localized: "Élément suivant"), enabled: card.hasNext
                ) { move(1) }
            }
            .frame(height: LHSizing.buttonRow, alignment: .leading)
        }
        .padding(.leading, 18)
        .opacity(item.busy ? 0.7 : 1)
        .frame(height: LHSizing.sentItemHeight, alignment: .top)
        .clipped()
    }

    @ViewBuilder private var text: some View {
        let lines = VStack(alignment: .leading, spacing: LHSizing.duplicateSpacing) {
            ForEach(Array(item.lines.enumerated()), id: \.offset) { index, line in
                Text(line).font(.system(size: 11.5)).foregroundStyle(.white.opacity(index == 0 ? 0.9 : 0.58))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: LHSizing.duplicateTitleLine, alignment: .leading)
                    .frame(height: LHSizing.duplicateTitleLine)
            }
        }
        // `plan` refuse tout autre schéma que `message`.
        if !item.lines.isEmpty, let plan = LHItemOpening.plan(mailLink: item.mailLink) {
            Button {
                TaskOpener.open(plan)
            } label: {
                lines.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            lines
        }
    }
}
