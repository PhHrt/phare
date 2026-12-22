import Foundation

/// Un geste à envoyer à `POST /api/lh/geste`. Chaque geste que Portal accepte est journalisé et annulable ;
/// la réponse donne l'identifiant à renvoyer avec `annuler`.
public struct LHGestureRequest: Equatable, Sendable {
    public var gesture: String
    public var proposalID: String?
    public var habit: String?
    public var slot: LHSlot?
    /// Un jour au format AAAA-MM-JJ.
    public var day: String?
    public var value: Double?
    public var actionID: String?
    /// La tâche visée (gestes `terminer`, `demain`, `pas_pertinent`).
    public var taskID: String?
    /// Le groupe de doublons visé (gestes `regrouper`, `pas_doublon`).
    public var groupID: String?
    /// L'élément des mails envoyés visé (gestes `envoi_*`, `relance_*`).
    public var sendID: String?

    public init(
        gesture: String, proposalID: String? = nil, habit: String? = nil, slot: LHSlot? = nil, day: String? = nil,
        value: Double? = nil, actionID: String? = nil, taskID: String? = nil, groupID: String? = nil,
        sendID: String? = nil
    ) {
        self.sendID = sendID
        self.groupID = groupID
        self.taskID = taskID
        self.gesture = gesture
        self.proposalID = proposalID
        self.habit = habit
        self.slot = slot
        self.day = day
        self.value = value
        self.actionID = actionID
    }

    /// Défait le geste `actionID`.
    public static func undo(_ actionID: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "annuler", actionID: actionID)
    }

    /// Coche la tâche : « fait ».
    public static func complete(taskID: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "terminer", taskID: taskID)
    }

    /// Reporte la tâche à demain.
    public static func postpone(taskID: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "demain", taskID: taskID)
    }

    /// « Pas pertinent » : une tâche tirée d'un mail qui n'a pas lieu d'être.
    public static func notRelevant(taskID: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "pas_pertinent", taskID: taskID)
    }

    /// Regroupe les tâches du groupe de doublons : la gardée absorbe les autres (cochées, jamais supprimées).
    public static func regroup(groupID: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "regrouper", groupID: groupID)
    }

    /// « Pas un doublon » : écarte le groupe.
    public static func notDuplicate(groupID: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "pas_doublon", groupID: groupID)
    }

    /// « C'est fait » : le mail envoyé montre que la tâche est faite.
    public static func sendDone(id: String) -> LHGestureRequest { LHGestureRequest(gesture: "envoi_fait", sendID: id) }

    /// « Pas encore » : la tâche reste à faire.
    public static func sendNotDone(id: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "envoi_pas_fait", sendID: id)
    }

    /// Rouvre une tâche cochée d'après un mail envoyé.
    public static func sendReopen(id: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "envoi_rouvrir", sendID: id)
    }

    /// Crée la tâche de relance d'un envoi resté sans réponse.
    public static func followUpCreate(id: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "relance_creer", sendID: id)
    }

    /// « Pas la peine » de relancer.
    public static func followUpDismiss(id: String) -> LHGestureRequest {
        LHGestureRequest(gesture: "relance_inutile", sendID: id)
    }

    /// Le corps JSON du contrat (`geste`, `id_proposition`, `habitude`, `creneau`, `jour`, `valeur`, `id_action`,
    /// `id_tache`, `id_groupe`, `id_envoi`).
    public func body() -> Data? {
        var json: [String: Any] = ["geste": gesture]
        if let proposalID { json["id_proposition"] = proposalID }
        if let habit { json["habitude"] = habit }
        if let day { json["jour"] = day }
        if let value { json["valeur"] = value }
        if let actionID { json["id_action"] = actionID }
        if let taskID { json["id_tache"] = taskID }
        if let groupID { json["id_groupe"] = groupID }
        if let sendID { json["id_envoi"] = sendID }
        if let start = slot?.start, let end = slot?.end {
            json["creneau"] = ["debut": ISODate.format(start), "fin": ISODate.format(end)]
        }
        return try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
    }
}

/// Ce que Portal répond à un geste réussi (200).
public struct LHGestureReply: Equatable, Sendable {
    public var message: String
    /// Le geste peut être défait avec `undoID`.
    public var isUndoable: Bool
    public var undoID: String?
    /// Portal a fait ce qui était demandé (`ok` du contrat) ; faux : le message dit pourquoi, rien n'a changé.
    public var isOK: Bool = true
}

/// Le résultat d'un geste, lu depuis le statut et le corps de la réponse. Pur : testé sur les exemples du contrat.
public enum LHGestureResult: Equatable, Sendable {
    case done(LHGestureReply)
    /// 409 : le créneau est pris ; Portal joint les propositions à jour.
    case conflict(message: String, proposals: [LHProposal])
    /// 400 (ou autre refus lisible) : le message de Portal.
    case rejected(message: String)
    /// 401 ou 403 : le jeton n'est plus accepté.
    case unauthorized
    /// Pas de réponse de Portal.
    case unreachable

    public static func parse(status: Int, data: Data) -> LHGestureResult {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let error = (json?["erreur"] as? String) ?? (json?["message"] as? String)
        switch status {
        case 200:
            let undo = (json?["annuler"] as? [String: Any])?["id_action"] as? String
            let undoable = (json?["annulable"] as? Bool ?? false) && !(undo ?? "").isEmpty
            return .done(
                LHGestureReply(
                    message: (json?["message"] as? String) ?? "", isUndoable: undoable, undoID: undoable ? undo : nil,
                    isOK: json?["ok"] as? Bool ?? true))
        case 409:
            let wrapper = (try? JSONDecoder().decode(NewProposals.self, from: data))?.proposals ?? []
            return .conflict(message: error ?? String(localized: "Ce créneau vient d'être pris."), proposals: wrapper)
        case 401, 403:
            return .unauthorized
        default:
            return .rejected(message: error ?? String(localized: "Portal n'a pas pu faire ça."))
        }
    }

    private struct NewProposals: Decodable {
        let proposals: [LHProposal]
        private enum K: String, CodingKey { case nouvelles }
        init(from decoder: Decoder) throws {
            proposals = try decoder.container(keyedBy: K.self).list(.nouvelles)
        }
    }
}

/// Le message montré après un geste, et le ↶ qui le défait (30 s).
public struct LHFeedback: Equatable, Sendable {
    /// Combien de temps ↶ reste visible, et combien de temps un message sans ↶ reste affiché.
    public static let undoSeconds: TimeInterval = 30
    public static let messageSeconds: TimeInterval = 5

    public var message: String
    public var undoID: String?

    public init(message: String, undoID: String? = nil) {
        self.message = message
        self.undoID = undoID
    }

    public var lifetime: TimeInterval { undoID == nil ? Self.messageSeconds : Self.undoSeconds }
}
