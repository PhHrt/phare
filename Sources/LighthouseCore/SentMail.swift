import CoreGraphics
import Foundation

/// Une tâche 📧 cochée parce qu'un mail envoyé montre qu'elle est faite.
public struct LHSentTicked: Equatable, Sendable, Decodable {
    public var id: String
    public var title: String
    public var recipient: String
    public var tickedAt: Date?
    public var mailLink: String?

    public init(
        id: String = "", title: String = "", recipient: String = "", tickedAt: Date? = nil, mailLink: String? = nil
    ) {
        self.id = id
        self.title = title
        self.recipient = recipient
        self.tickedAt = tickedAt
        self.mailLink = mailLink
    }

    private enum K: String, CodingKey { case id, titre, destinataire, coche_le, lien_mail }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            id: c.value(.id, ""), title: c.value(.titre, ""), recipient: c.value(.destinataire, ""),
            tickedAt: c.date(.coche_le), mailLink: c.value(.lien_mail, nil as String?))
    }
}

/// Un envoi qui a peut-être fait une tâche : Portal demande « Fait ? ».
public struct LHSentToConfirm: Equatable, Sendable, Decodable {
    public var id: String
    public var taskID: String
    public var title: String
    public var recipient: String
    public var sentAt: Date?
    public var mailLink: String?

    public init(
        id: String = "", taskID: String = "", title: String = "", recipient: String = "", sentAt: Date? = nil,
        mailLink: String? = nil
    ) {
        self.id = id
        self.taskID = taskID
        self.title = title
        self.recipient = recipient
        self.sentAt = sentAt
        self.mailLink = mailLink
    }

    private enum K: String, CodingKey { case id, id_tache, titre, destinataire, envoye_le, lien_mail }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            id: c.value(.id, ""), taskID: c.value(.id_tache, ""), title: c.value(.titre, ""),
            recipient: c.value(.destinataire, ""), sentAt: c.date(.envoye_le),
            mailLink: c.value(.lien_mail, nil as String?))
    }
}

/// Un envoi resté sans réponse.
public struct LHSentFollowUp: Equatable, Sendable, Decodable {
    public var id: String
    public var recipient: String
    public var subject: String
    /// Ce que le mail demandait ; vide : on montre l'objet.
    public var request: String
    public var sentAt: Date?
    public var days: Int?
    public var mailLink: String?

    public init(
        id: String = "", recipient: String = "", subject: String = "", request: String = "", sentAt: Date? = nil,
        days: Int? = nil, mailLink: String? = nil
    ) {
        self.id = id
        self.recipient = recipient
        self.subject = subject
        self.request = request
        self.sentAt = sentAt
        self.days = days
        self.mailLink = mailLink
    }

    private enum K: String, CodingKey { case id, destinataire, objet, demande, envoye_le, jours, lien_mail }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(
            id: c.value(.id, ""), recipient: c.value(.destinataire, ""), subject: c.value(.objet, ""),
            request: c.value(.demande, ""), sentAt: c.date(.envoye_le), days: c.value(.jours, nil as Int?),
            mailLink: c.value(.lien_mail, nil as String?))
    }
}

/// Ce que Portal tire des mails envoyés (`envoyes` dans le tiroir).
public struct LHSent: Equatable, Sendable, Decodable {
    public var ticked: [LHSentTicked]
    public var toConfirm: [LHSentToConfirm]
    public var followUps: [LHSentFollowUp]

    public init(ticked: [LHSentTicked] = [], toConfirm: [LHSentToConfirm] = [], followUps: [LHSentFollowUp] = []) {
        self.ticked = ticked
        self.toConfirm = toConfirm
        self.followUps = followUps
    }

    private enum K: String, CodingKey { case cochees, a_confirmer, relances }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(ticked: c.list(.cochees), toConfirm: c.list(.a_confirmer), followUps: c.list(.relances))
    }

    public var count: Int { ticked.count + toConfirm.count + followUps.count }

    func shifted(by seconds: TimeInterval) -> LHSent {
        LHSent(
            ticked: ticked.map {
                var t = $0
                t.tickedAt = t.tickedAt?.addingTimeInterval(seconds)
                return t
            },
            toConfirm: toConfirm.map {
                var t = $0
                t.sentAt = t.sentAt?.addingTimeInterval(seconds)
                return t
            },
            followUps: followUps.map {
                var t = $0
                t.sentAt = t.sentAt?.addingTimeInterval(seconds)
                return t
            })
    }
}

/// Les bandeaux dépliables de Courrier : un seul ouvert à la fois.
public enum LHMailBanner: Equatable, Sendable {
    case duplicates, sent

    /// Toucher un bandeau l'ouvre (et replie l'autre) ; le toucher ouvert le replie.
    public static func toggled(_ open: LHMailBanner?, tap: LHMailBanner) -> LHMailBanner? {
        open == tap ? nil : tap
    }
}

/// Un bouton d'un élément des mails envoyés.
public struct LHSentAction: Equatable, Sendable {
    public var label: String
    public var prominent: Bool
    public var request: LHGestureRequest
}

/// Un élément du bandeau, prêt à dessiner. En mode discret : ni texte ni lien.
public struct LHSentItemCard: Equatable, Sendable, Identifiable {
    public var id: String
    /// « Fait ? », « Sans réponse » ou « Cochée par votre mail ».
    public var label: String
    /// L'étiquette est en couleur discrète (élément cochée : rien à décider).
    public var quiet: Bool
    /// L'ancienneté, à droite de l'étiquette ; nil quand la seconde ligne la dit déjà.
    public var age: String?
    /// Deux lignes au plus.
    public var lines: [String]
    /// Le mail envoyé ; nil si absent ou masqué.
    public var mailLink: String?
    public var actions: [LHSentAction]
    /// Un geste est en cours sur cet élément : indicateur.
    public var busy: Bool
}

/// Le bandeau « Mails envoyés » de Courrier : replié par défaut, un élément à la fois une fois déplié.
public struct LHSentCard: Equatable, Sendable {
    public var title: String
    public var expanded: Bool
    public var item: LHSentItemCard?
    /// Position de l'élément montré (à partir de 0, bornée) et nombre d'éléments.
    public var index: Int
    public var total: Int

    public var position: String { "\(index + 1)/\(total)" }
    public var hasPrevious: Bool { index > 0 }
    public var hasNext: Bool { index < total - 1 }

    /// Fixe : ne dépend ni du nombre d'éléments ni de leur contenu (voir `LHSizing.sentItemHeight`).
    public var contentHeight: CGFloat {
        expanded ? LHSizing.rowLine + LHSizing.duplicateSpacing + LHSizing.sentItemHeight : LHSizing.rowLine
    }
}

extension LHSizing {
    /// En-tête, deux lignes, rangée de boutons et 3 écarts : 16 + 2×16 + 26 + 3×6 = 92.
    public static let sentItemHeight: CGFloat =
        headerLine + duplicateTitleLine * 2 + buttonRow + duplicateSpacing * 3
}

extension LHPlan {
    /// Le bandeau « Mails envoyés » : présent si Portal annonce la capacité et qu'il y a au moins un élément.
    static func sentCard(_ c: Context) -> LHCard? {
        guard c.sent, let sent = c.snapshot?.sent, sent.count > 0 else { return nil }
        let items = sentItems(sent, c)
        let index = min(max(c.sentIndex, 0), items.count - 1)
        return LHCard(
            label: String(localized: "Mails envoyés"), seen: c.seen,
            kind: .sent(
                LHSentCard(
                    title: sentTitle(sent), expanded: c.expandedSent, item: c.expandedSent ? items[index] : nil,
                    index: index, total: items.count)))
    }

    /// Ce qui demande une décision d'abord ; les cochées seulement quand il n'y a rien d'autre.
    static func sentTitle(_ sent: LHSent) -> String {
        var parts: [String] = []
        if !sent.toConfirm.isEmpty { parts.append(String(localized: "\(sent.toConfirm.count) à confirmer")) }
        let n = sent.followUps.count
        if n > 0 { parts.append(n == 1 ? String(localized: "1 relance") : String(localized: "\(n) relances")) }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        return sent.ticked.count == 1
            ? String(localized: "1 tâche cochée") : String(localized: "\(sent.ticked.count) tâches cochées")
    }

    /// « aujourd'hui », « hier », « il y a 3 jours » ; nil sans date.
    private static func sentAge(_ date: Date?, _ c: Context) -> String? {
        guard let date else { return nil }
        let days =
            c.calendar.dateComponents(
                [.day], from: c.calendar.startOfDay(for: date), to: c.calendar.startOfDay(for: c.now)
            ).day ?? 0
        if days <= 0 { return String(localized: "aujourd'hui") }
        return days == 1 ? String(localized: "hier") : String(localized: "il y a \(days) jours")
    }

    /// Les éléments dans l'ordre : à confirmer, relances, cochées.
    private static func sentItems(_ sent: LHSent, _ c: Context) -> [LHSentItemCard] {
        let masking = c.privacy.maskReason != nil
        func item(
            _ id: String, _ label: String, quiet: Bool = false, age: String?, lines: [String], link: String?,
            _ actions: [LHSentAction]
        ) -> LHSentItemCard {
            LHSentItemCard(
                id: id, label: label, quiet: quiet, age: age,
                lines: masking ? [] : lines.filter { !$0.isEmpty }, mailLink: masking ? nil : link, actions: actions,
                busy: c.busySent.contains(id))
        }
        let confirm = sent.toConfirm.map { s -> LHSentItemCard in
            let age = sentAge(s.sentAt, c)
            var sentence =
                s.recipient.isEmpty
                ? String(localized: "Mail envoyé") : String(localized: "Mail envoyé à \(s.recipient)")
            if let age { sentence += ", \(age)" }
            return item(
                s.id, String(localized: "Fait ?"), age: masking ? age : nil,
                lines: [MailTitle.clean(s.title), sentence], link: s.mailLink,
                [
                    LHSentAction(label: String(localized: "C'est fait"), prominent: true, request: .sendDone(id: s.id)),
                    LHSentAction(
                        label: String(localized: "Pas encore"), prominent: false, request: .sendNotDone(id: s.id)),
                ])
        }
        let follow = sent.followUps.map { s -> LHSentItemCard in
            let age = s.days.map {
                $0 == 1 ? String(localized: "depuis 1 jour") : String(localized: "depuis \($0) jours")
            }
            return item(
                s.id, String(localized: "Sans réponse"), age: age,
                lines: [s.recipient, s.request.isEmpty ? s.subject : s.request], link: s.mailLink,
                [
                    LHSentAction(
                        label: String(localized: "Créer la tâche"), prominent: true,
                        request: .followUpCreate(id: s.id)),
                    LHSentAction(
                        label: String(localized: "Pas la peine"), prominent: false,
                        request: .followUpDismiss(id: s.id)),
                ])
        }
        let ticked = sent.ticked.map { s in
            item(
                s.id, String(localized: "Cochée par votre mail"), quiet: true, age: sentAge(s.tickedAt, c),
                lines: [MailTitle.clean(s.title), s.recipient], link: s.mailLink,
                [LHSentAction(label: String(localized: "Rouvrir"), prominent: false, request: .sendReopen(id: s.id))])
        }
        return confirm + follow + ticked
    }
}
