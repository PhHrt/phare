import CoreGraphics
import Foundation

/// Un choix d'un menu (« Autre heure ») : son libellé et le geste qu'il envoie.
public struct LHChoice: Equatable, Sendable {
    public var label: String
    public var request: LHGestureRequest
}

/// Un bouton d'une carte : ce qu'il dit et ce qu'il fait. Le dessin appartient à l'édition ; le choix des boutons,
/// ici.
public struct LHAction: Equatable, Sendable, Identifiable {
    public enum Style: Equatable, Sendable { case primary, secondary, quiet }
    public enum Effect: Equatable, Sendable {
        case gesture(LHGestureRequest)
        case choose([LHChoice])
        /// Une adresse web, déjà validée (`http` ou `https`).
        case open(URL)
    }

    public var id: String
    public var label: String
    public var style: Style
    public var effect: Effect
    /// Une bulle d'aide (le libellé complet d'un lien raccourci).
    public var help: String?

    public init(id: String, label: String, style: Style, effect: Effect, help: String? = nil) {
        self.id = id
        self.label = label
        self.style = style
        self.effect = effect
        self.help = help
    }
}

/// Une proposition de « À caser », prête à dessiner.
public struct LHProposalCard: Equatable, Sendable {
    public var glyph: String
    public var title: String
    public var phrase: String
    public var reason: String
    public var conditions: String?
    /// La première : plus de place pour la phrase.
    public var isFeatured: Bool
    /// Poser, Autre heure, Ouvrir.
    public var main: [LHAction]
    /// Plus tard, Pas cette fois, Pas utile.
    public var quiet: [LHAction]

    public var phraseLines: Int { isFeatured ? 3 : 2 }

    /// Hauteur du contenu (sous le libellé de la carte).
    var contentHeight: CGFloat {
        var blocks: [CGFloat] = [LHSizing.proposalTitle, CGFloat(phraseLines) * LHSizing.proposalLine]
        if !reason.isEmpty { blocks.append(LHSizing.proposalSmall) }
        if conditions != nil { blocks.append(LHSizing.proposalSmall) }
        if !main.isEmpty { blocks.append(LHSizing.buttonRow) }
        if !quiet.isEmpty { blocks.append(LHSizing.quietRow) }
        return blocks.reduce(0, +) + LHSizing.proposalSpacing * CGFloat(blocks.count - 1)
    }
}

/// Les sept pastilles de la semaine : un état par jour.
public enum LHDotState: Equatable, Sendable { case done, short, probable, missed, none, upcoming }

/// Une barre d'objectif : « 20 / 30 min ».
public struct LHGoalBar: Equatable, Sendable {
    public var fraction: Double
    public var text: String
}

/// Une ligne de la carte « Habitudes ».
public struct LHHabitRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var glyph: String
    public var title: String
    public var stateText: String
    public var stateTone: LHTone
    /// « 5 jours de suite » : la série en cours seulement.
    public var streak: String?
    public var dots: [LHDotState]
    public var goal: LHGoalBar?
    public var actions: [LHAction]

    var height: CGFloat {
        var blocks: [CGFloat] = [LHSizing.habitTitle, LHSizing.habitWeek]
        if goal != nil { blocks.append(LHSizing.habitGoal) }
        if !actions.isEmpty { blocks.append(LHSizing.buttonRow) }
        return blocks.reduce(0, +) + LHSizing.habitSpacing * CGFloat(blocks.count - 1)
    }
}

/// La carte « Habitudes » : la liste du jour, et « + N autres » si elle ne tient pas.
public struct LHHabitsCard: Equatable, Sendable {
    public var rows: [LHHabitRow]
    public var more: String?

    var contentHeight: CGFloat {
        var h = rows.reduce(0) { $0 + $1.height } + LHSizing.habitRowGap * CGFloat(max(rows.count - 1, 0))
        if more != nil { h += LHSizing.habitRowGap + LHSizing.moreLine }
        return h
    }
}

/// « Russe fait ce matin ? » et ses réponses.
public struct LHQuestionCard: Equatable, Sendable {
    public var text: String
    public var actions: [LHAction]

    var contentHeight: CGFloat {
        LHSizing.questionText + (actions.isEmpty ? 0 : LHSizing.proposalSpacing + LHSizing.buttonRow)
    }
}

/// Le message qui suit un geste, avec ↶ quand on peut le défaire.
public struct LHFeedbackLine: Equatable, Sendable {
    public var message: String
    public var undo: LHAction?
}
