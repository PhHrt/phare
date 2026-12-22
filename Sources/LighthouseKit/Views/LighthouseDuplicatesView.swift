import LighthouseCore
import PhareCore
import PhareUI
import SwiftUI

/// Le bandeau « Doublons » : une ligne (titre et chevron) qui déplie les groupes proposés au regroupement.
/// Les hauteurs sont celles de `LHSizing` / `LHDuplicatesCard`.
struct DuplicatesView: View {
    let card: LHDuplicatesCard
    let perform: GestureHandler
    let toggle: @MainActor () -> Void
    let move: GroupMoveHandler

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.duplicateSpacing) {
            BannerTitle(title: card.title, expanded: card.expanded, toggle: toggle)
            if card.expanded, let group = card.group {
                DuplicateGroupView(group: group, card: card, perform: perform, move: move)
            }
        }
        // Le cadre annoncé à `LHSizing` : rien ne déborde (zones de clic et hauteur de la page restent justes).
        .frame(height: card.contentHeight, alignment: .top)
        .clipped()
        .animation(.easeInOut(duration: 0.18), value: card)
    }
}

/// Un groupe déplié : étiquette, source et nombre ; la gardée, les absorbées ; les deux boutons.
private struct DuplicateGroupView: View {
    let group: LHDuplicateGroupCard
    let card: LHDuplicatesCard
    let perform: GestureHandler
    let move: GroupMoveHandler
    @Environment(\.phareTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.duplicateSpacing) {
            HStack(spacing: 6) {
                Text(group.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(group.sure ? .white.opacity(0.7) : Faisceau.color(.soon, theme: theme))
                if let source = group.source {
                    Text(source).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(group.count).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            .frame(height: LHSizing.headerLine)
            if let keep = group.keep {
                title(keep, opacity: 0.9)
                ForEach(Array(group.absorbed.enumerated()), id: \.offset) { _, text in title(text, opacity: 0.58) }
                if let more = group.more {
                    Text(more).font(.system(size: 11)).foregroundStyle(.white.opacity(0.38))
                        .frame(height: LHSizing.moreLine, alignment: .leading)
                }
            }
            // les boutons restent au même endroit d'un groupe à l'autre : le vide d'un groupe court va au-dessus
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                button(String(localized: "Regrouper"), prominent: true, .regroup(groupID: group.id))
                button(String(localized: "Pas un doublon"), prominent: false, .notDuplicate(groupID: group.id))
                if group.busy { ProgressView().controlSize(.small).scaleEffect(0.7) }
                Spacer(minLength: 0)
                BannerArrow(
                    symbol: "chevron.left", label: String(localized: "Groupe précédent"), enabled: card.hasPrevious
                ) { move(-1) }
                Text(card.position).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.58))
                BannerArrow(symbol: "chevron.right", label: String(localized: "Groupe suivant"), enabled: card.hasNext)
                {
                    move(1)
                }
            }
            .frame(height: LHSizing.buttonRow, alignment: .leading)
        }
        .padding(.leading, 18)
        .opacity(group.busy ? 0.7 : 1)
        .frame(height: LHSizing.duplicateGroupHeight, alignment: .top)
        .clipped()
    }

    private func title(_ text: String, opacity: Double) -> some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(opacity)).lineLimit(1)
            .frame(height: LHSizing.duplicateTitleLine, alignment: .leading)
    }

    private func button(_ label: String, prominent: Bool, _ request: LHGestureRequest) -> some View {
        BannerButton(label: label, prominent: prominent, disabled: group.busy) { perform(request) }
    }
}

/// La ligne repliée d'un bandeau de Courrier : chevron et titre.
struct BannerTitle: View {
    let title: String
    let expanded: Bool
    let toggle: @MainActor () -> Void

    var body: some View {
        Button {
            toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .frame(width: 18)
                Text(title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: LHSizing.rowLine)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(expanded ? String(localized: "déplié") : String(localized: "replié"))
    }
}

/// Une flèche de la navigation « ‹ 1/8 › » d'un bandeau.
struct BannerArrow: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: @MainActor () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(enabled ? 0.8 : 0.25))
                .frame(width: 22, height: LHSizing.buttonRow).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Un bouton de bandeau : plein (action principale) ou au trait.
struct BannerButton: View {
    let label: String
    let prominent: Bool
    let disabled: Bool
    let action: @MainActor () -> Void
    @Environment(\.phareTheme) private var theme

    var body: some View {
        Button {
            action()
        } label: {
            if prominent {
                Text(label).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(theme.onAccent)
                    .padding(.horizontal, 10).frame(height: 24).background(Capsule().fill(theme.accent))
            } else {
                Text(label).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 0.75))
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}
