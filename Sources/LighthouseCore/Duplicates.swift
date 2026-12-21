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
}

/// Le bandeau « N groupes à regrouper » en tête de Courrier : replié par défaut, déplié d'un clic.
public struct LHDuplicatesCard: Equatable, Sendable {
    public var title: String
    public var expanded: Bool
    /// Le groupe montré (un seul à la fois) ; nil tant que le bandeau est replié.
    public var group: LHDuplicateGroupCard?
    /// Position du groupe montré (à partir de 0, bornée) et nombre de groupes : « 1/8 ».
    public var index: Int
    public var total: Int

    public var position: String { "\(index + 1)/\(total)" }
    public var hasPrevious: Bool { index > 0 }
    public var hasNext: Bool { index < total - 1 }

    /// Fixe : ne dépend ni du nombre de groupes ni de leur contenu (voir `LHSizing.duplicateGroupHeight`).
    public var contentHeight: CGFloat {
        expanded ? LHSizing.rowLine + LHSizing.duplicateSpacing + LHSizing.duplicateGroupHeight : LHSizing.rowLine
    }
}

extension LHSizing {
    public static let duplicateTitleLine: CGFloat = 16
    public static let duplicateSpacing: CGFloat = 6
    /// Titres d'absorbées montrés avant « … N autres ».
    public static let duplicateMaxTitles = 3
    /// Hauteur d'un groupe, calculée sur le cas le plus haut : en-tête, gardée, 3 absorbées, « … N autres », puis la
    /// rangée de boutons et de navigation, avec 6 écarts : 16 + 16 + 3×16 + 14 + 26 + 6×6 = 156.
    public static let duplicateGroupHeight: CGFloat =
        headerLine + duplicateTitleLine * CGFloat(1 + duplicateMaxTitles) + moreLine + buttonRow
        + duplicateSpacing * CGFloat(duplicateMaxTitles + 3)
}

extension LHPlan {
    /// Le bandeau « Doublons » : présent si Portal annonce la capacité et que la liste n'est pas vide.
    static func duplicatesCard(_ c: Context) -> LHCard? {
        guard c.duplicates, let groups = c.snapshot?.duplicates, !groups.isEmpty else { return nil }
        let masking = c.privacy.maskReason != nil
        let title =
            groups.count == 1
            ? String(localized: "1 groupe à regrouper") : String(localized: "\(groups.count) groupes à regrouper")
        let index = min(max(c.duplicatesIndex, 0), groups.count - 1)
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
            kind: .duplicates(
                LHDuplicatesCard(
                    title: title, expanded: c.expandedDuplicates, group: c.expandedDuplicates ? cards[index] : nil,
                    index: index, total: groups.count)))
    }
}
