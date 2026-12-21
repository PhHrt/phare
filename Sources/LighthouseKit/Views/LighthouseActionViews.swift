import AppKit
import LighthouseCore
import PhareCore
import PhareUI
import SwiftUI

/// Ce qu'un bouton déclenche : envoyer un geste à Portal. Fourni par la page (qui le branche sur le store).
typealias GestureHandler = @MainActor (LHGestureRequest) -> Void
/// Ce qu'une carte cliquable déclenche : changer de page du tiroir (identifiant de page).
/// Déplie ou replie un groupe de tâches de mails (sa clé).
typealias GroupHandler = @MainActor (String) -> Void

/// Passe au groupe de doublons précédent (−1) ou suivant (+1).
typealias GroupMoveHandler = @MainActor (Int) -> Void

typealias PageHandler = @MainActor (String) -> Void

/// Un bouton d'une carte : plein (action principale), au trait (autre action) ou simple texte (écarter).
/// Les hauteurs sont celles de `LHSizing` (la rangée mesure `buttonRow`, le texte seul `quietRow`).
private struct ActionButton: View {
    let action: LHAction
    let perform: GestureHandler
    @Environment(\.phareTheme) private var theme

    var body: some View {
        switch action.effect {
        case .gesture(let request):
            Button {
                perform(request)
            } label: {
                label(chevron: false)
            }
            .buttonStyle(.plain).help(action.help ?? "")
        case .open(let url):
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                label(chevron: false)
            }
            .buttonStyle(.plain).help(action.help ?? "")
        case .choose(let choices):
            Menu {
                ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                    Button(choice.label) { perform(choice.request) }
                }
            } label: {
                label(chevron: true)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        }
    }

    @ViewBuilder private func label(chevron: Bool) -> some View {
        let text = HStack(spacing: 3) {
            Text(action.label).lineLimit(1)
            if chevron { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
        }
        switch action.style {
        case .primary:
            text.font(.system(size: 11.5, weight: .semibold)).foregroundStyle(theme.onAccent)
                .padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().fill(theme.accent))
        case .secondary:
            text.font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 0.75))
        case .quiet:
            text.font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).frame(height: LHSizing.quietRow)
        }
    }
}

/// Une rangée de boutons, alignée à gauche.
private struct ButtonRow: View {
    let actions: [LHAction]
    let height: CGFloat
    let spacing: CGFloat
    let perform: GestureHandler

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(actions) { ActionButton(action: $0, perform: perform) }
            Spacer(minLength: 0)
        }
        .frame(height: height, alignment: .leading)
    }
}

/// Une proposition de « À caser » : glyphe et titre, phrase, raison en petit, conditions, boutons.
struct ProposalView: View {
    let card: LHProposalCard
    let perform: GestureHandler

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.proposalSpacing) {
            HStack(spacing: 6) {
                Text(card.glyph).font(.system(size: 14))
                Text(card.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
            .frame(height: LHSizing.proposalTitle, alignment: .leading)
            Text(card.phrase)
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(card.phraseLines)
                .frame(
                    maxWidth: .infinity, minHeight: CGFloat(card.phraseLines) * LHSizing.proposalLine,
                    maxHeight: CGFloat(card.phraseLines) * LHSizing.proposalLine, alignment: .topLeading)
            if !card.reason.isEmpty {
                Text(card.reason).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4)).lineLimit(1)
                    .frame(height: LHSizing.proposalSmall, alignment: .leading)
            }
            if let conditions = card.conditions {
                Text(conditions).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.58)).lineLimit(1)
                    .frame(height: LHSizing.proposalSmall, alignment: .leading)
            }
            if !card.main.isEmpty {
                ButtonRow(actions: card.main, height: LHSizing.buttonRow, spacing: 6, perform: perform)
            }
            if !card.quiet.isEmpty {
                ButtonRow(actions: card.quiet, height: LHSizing.quietRow, spacing: 12, perform: perform)
            }
        }
    }
}

/// La liste du jour des habitudes : titre et état, pastilles de la semaine et série, barre d'objectif, boutons.
struct HabitsView: View {
    let card: LHHabitsCard
    let perform: GestureHandler
    @Environment(\.phareTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.habitRowGap) {
            ForEach(card.rows) { row in
                VStack(alignment: .leading, spacing: LHSizing.habitSpacing) {
                    HStack(spacing: 6) {
                        Text(row.glyph).font(.system(size: 13))
                        Text(row.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(row.stateText).font(.system(size: 11))
                            .foregroundStyle(Faisceau.color(row.stateTone, theme: theme))
                    }
                    .frame(height: LHSizing.habitTitle)
                    HStack(spacing: 10) {
                        HStack(spacing: 4) { ForEach(Array(row.dots.enumerated()), id: \.offset) { Dot(state: $1) } }
                        if let streak = row.streak {
                            Text(streak).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.58)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(height: LHSizing.habitWeek)
                    if let goal = row.goal {
                        HStack(spacing: 8) {
                            GoalBar(fraction: goal.fraction)
                            Text(goal.text).font(.system(size: 10.5)).monospacedDigit()
                                .foregroundStyle(.white.opacity(0.58)).lineLimit(1)
                        }
                        .frame(height: LHSizing.habitGoal)
                    }
                    if !row.actions.isEmpty {
                        ButtonRow(actions: row.actions, height: LHSizing.buttonRow, spacing: 6, perform: perform)
                    }
                }
            }
            if let more = card.more {
                Text(more).font(.system(size: 11)).foregroundStyle(.white.opacity(0.38))
                    .frame(height: LHSizing.moreLine, alignment: .leading)
            }
        }
    }
}

/// Une pastille de la semaine : pleine (fait), cerclée (version courte), creuse en pointillé (probable), barrée
/// d'un trait (pas fait), à peine visible (rien, à venir).
private struct Dot: View {
    let state: LHDotState
    @Environment(\.phareTheme) private var theme

    var body: some View {
        ZStack {
            switch state {
            case .done: Circle().fill(theme.accent)
            case .short:
                Circle().fill(theme.accent.opacity(0.35))
                Circle().strokeBorder(theme.accent, lineWidth: 1)
            case .probable:
                Circle().strokeBorder(theme.accent.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
            case .missed: Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1)
            case .none: Circle().fill(.white.opacity(0.14))
            case .upcoming: Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
            }
        }
        .frame(width: 9, height: 9)
    }
}

/// Une barre de progression à plat.
private struct GoalBar: View {
    let fraction: Double
    @Environment(\.phareTheme) private var theme

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(theme.accent).frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 4)
    }
}

/// La question du jour : le texte, puis ses réponses.
struct QuestionView: View {
    let card: LHQuestionCard
    let perform: GestureHandler

    var body: some View {
        VStack(alignment: .leading, spacing: LHSizing.proposalSpacing) {
            Text(card.text).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                .frame(height: LHSizing.questionText, alignment: .leading)
            if !card.actions.isEmpty {
                ButtonRow(actions: card.actions, height: LHSizing.buttonRow, spacing: 6, perform: perform)
            }
        }
    }
}

/// Le message du dernier geste, et ↶.
struct FeedbackView: View {
    let line: LHFeedbackLine
    let perform: GestureHandler

    var body: some View {
        HStack(spacing: 8) {
            Text(line.message).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if let undo = line.undo, case .gesture(let request) = undo.effect {
                Button {
                    perform(request)
                } label: {
                    Text(undo.label).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(.plain).help(undo.help ?? "")
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
