import AppKit
import PhareCore
import SwiftUI

extension IslandModel {
    var agentSessions: [AgentSession] {
        get {
            if let layoutDemo { return layoutDemo.agentSessions }
            return realAgentSessions
        }
        set { realAgentSessions = newValue }
    }

    /// Toutes les sessions récentes, sans la limite de l'île : celles du tiroir.
    var allAgentSessions: [AgentSession] {
        get {
            if let layoutDemo { return layoutDemo.agentSessions }
            return realAllAgentSessions
        }
        set { realAllAgentSessions = newValue }
    }

    var activityVisible: Bool { Prefs.agentActivity && !agentSessions.isEmpty }

    func openNotice(_ request: PermissionRequest) {
        if let session = agentSessions.first(where: { $0.id == request.session }) { jumpToSession(session) }
        dismissNotice(request)
    }

    /// Hauteur de la carte en haut de l'île ouverte : autorisation, ou question et ses choix.
    var permissionCardHeight: CGFloat {
        guard let request = pendingPermission else { return 0 }
        if request.isPlan { return Layout.planCard + (textEntry == .planFeedback ? Layout.planFeedback : 0) }
        guard let question = request.questions.first else { return Layout.permissionCard }
        let most = request.questions.map(\.options.count).max() ?? question.options.count
        return Layout.questionHeader + CGFloat(most) * Layout.questionOption + Layout.questionFooter
    }

    /// Demande de Claude assez courte pour tenir en haut du Général (autorisation, question simple à 4 choix
    /// au plus) ; un plan ou une question longue a sa propre page.
    var claudeInline: Bool {
        guard let r = pendingPermission, !r.isPlan else { return false }
        guard r.isQuestion else { return true }
        return r.questions.count == 1 && !r.questions[0].multiSelect && r.questions[0].options.count <= 4
    }

    var claudeBannerHeight: CGFloat {
        guard claudeInline, let r = pendingPermission else { return 0 }
        return (r.isQuestion ? Layout.inlineQuestion : Layout.inlinePermission) + 10
    }

    /// Joue un liseré d'action (aussi appelé par la commande de debug `sweep`).
    func triggerActionSweep() { actionSweep &+= 1 }
}
