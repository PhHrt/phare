import CoreGraphics
import Foundation

/// Une tâche citée par un groupe de doublons : son identifiant, son titre, son échéance (texte du contrat).
public struct LHDuplicateTask: Equatable, Sendable, Decodable {
    public var id: String
    public var title: String
    public var due: String

    public init(id: String = "", title: String = "", due: String = "") {
        self.id = id
        self.title = title
        self.due = due
    }

    private enum K: String, CodingKey { case id_tache, titre, echeance }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(id: c.value(.id_tache, ""), title: c.value(.titre, ""), due: c.value(.echeance, ""))
    }
}

/// Un groupe de tâches 📧 que Portal propose de regrouper : la gardée absorbe les autres (cochées, pas supprimées).
public struct LHDuplicateGroup: Equatable, Sendable, Decodable, Identifiable {
    public var id: String
    /// Vrai : même fil de discussion (sûr). Faux : même expéditeur seulement, à vérifier.
    public var isSure: Bool
    public var reason: String
    public var source: String
    public var keep: LHDuplicateTask
    public var absorbed: [LHDuplicateTask]
    public var finalDue: String

    public init(
        id: String = "", isSure: Bool = false, reason: String = "", source: String = "",
        keep: LHDuplicateTask = .init(),
        absorbed: [LHDuplicateTask] = [], finalDue: String = ""
    ) {
        self.id = id
        self.isSure = isSure
        self.reason = reason
        self.source = source
        self.keep = keep
        self.absorbed = absorbed
        self.finalDue = finalDue
    }

    private enum K: String, CodingKey { case id, sur, raison, source, garde, absorbees, echeance_finale }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            id: c.value(.id, ""), isSure: c.value(.sur, false), reason: c.value(.raison, ""),
            source: c.value(.source, ""), keep: c.value(.garde, LHDuplicateTask()), absorbed: c.list(.absorbees),
            finalDue: c.value(.echeance_finale, ""))
    }

    /// Le nombre de tâches du groupe : la gardée et les absorbées.
    public var count: Int { 1 + absorbed.count }
}

/// Un groupe du bandeau, prêt à dessiner. En mode discret, titres et source sont absents.
public struct LHDuplicateGroupCard: Equatable, Sendable, Identifiable {
    public var id: String
    /// « Même fil » ou « À vérifier ».
    public var label: String
    public var sure: Bool
    /// Nom de la source ; nil quand il est masqué (ou vide).
    public var source: String?
    /// « N tâches ».
    public var count: String
    /// Titre de la gardée, marqué « (gardée) » ; nil quand masqué.
    public var keep: String?
    /// Titres des absorbées (3 au plus) ; vide quand masqué.
    public var absorbed: [String]
    /// « … N autres » quand il y en a plus de 3.
    public var more: String?
    /// Un geste est en cours sur ce groupe : boutons désactivés, indicateur.
    public var busy: Bool

    /// Hauteur : l'en-tête, les titres (s'ils sont montrés), les boutons.
    public var height: CGFloat {
        var lines: [CGFloat] = [LHSizing.headerLine]
        if keep != nil {
            lines.append(LHSizing.duplicateTitleLine)
            lines += Array(repeating: LHSizing.duplicateTitleLine, count: absorbed.count)
            if more != nil { lines.append(LHSizing.moreLine) }
        }
        lines.append(LHSizing.buttonRow)
        return lines.reduce(0, +) + LHSizing.duplicateSpacing * CGFloat(lines.count - 1)
    }
}

/// Le bandeau « N groupes à regrouper » en tête de Courrier : replié par défaut, déplié d'un clic.
public struct LHDuplicatesCard: Equatable, Sendable {
    public var title: String
    public var expanded: Bool
    public var groups: [LHDuplicateGroupCard]

    public var contentHeight: CGFloat {
        guard expanded else { return LHSizing.rowLine }
        return groups.reduce(LHSizing.rowLine) { $0 + LHSizing.duplicateSpacing + $1.height }
    }
}

extension LHSizing {
    public static let duplicateTitleLine: CGFloat = 16
    public static let duplicateSpacing: CGFloat = 6
    /// Titres d'absorbées montrés avant « … N autres ».
    public static let duplicateMaxTitles = 3
}

extension LHPlan {
    /// Le bandeau « Doublons » : présent si Portal annonce la capacité et que la liste n'est pas vide.
    static func duplicatesCard(_ c: Context) -> LHCard? {
        guard c.duplicates, let groups = c.snapshot?.duplicates, !groups.isEmpty else { return nil }
        let masking = c.privacy.maskReason != nil
        let title =
            groups.count == 1
            ? String(localized: "1 groupe à regrouper") : String(localized: "\(groups.count) groupes à regrouper")
        let cards = groups.map { g -> LHDuplicateGroupCard in
            let shown = g.absorbed.prefix(LHSizing.duplicateMaxTitles).map { MailTitle.clean($0.title) }
            let rest = g.absorbed.count - shown.count
            return LHDuplicateGroupCard(
                id: g.id, label: g.isSure ? String(localized: "Même fil") : String(localized: "À vérifier"),
                sure: g.isSure, source: masking || g.source.isEmpty ? nil : g.source,
                count: String(localized: "\(g.count) tâches"),
                keep: masking ? nil : String(localized: "\(MailTitle.clean(g.keep.title)) (gardée)"),
                absorbed: masking ? [] : Array(shown),
                more: masking || rest <= 0 ? nil : String(localized: "… \(rest) autres"),
                busy: c.busyDuplicates.contains(g.id))
        }
        return LHCard(
            label: String(localized: "Doublons"), seen: c.seen,
            kind: .duplicates(LHDuplicatesCard(title: title, expanded: c.expandedDuplicates, groups: cards)))
    }
}
