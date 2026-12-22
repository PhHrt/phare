import CoreGraphics
import Foundation
import PhareCore

/// Pourquoi le contenu sensible est masqué.
public enum LHMaskReason: Equatable, Sendable {
    case discreetMode
    case screenSharing
}

/// Ce qui peut être montré : pendant un partage d'écran, ou en mode discret, les titres `sensible` sont masqués.
public struct LHPrivacy: Equatable, Sendable {
    public var maskReason: LHMaskReason?
    public init(maskReason: LHMaskReason? = nil) { self.maskReason = maskReason }
    public static let open = LHPrivacy()
}

/// Ton d'un texte, traduit en couleur par l'édition (le thème décide de la teinte).
public enum LHTone: Equatable, Sendable {
    case normal, faint, soon, late
}

/// La tâche (Rappels) qu'une ligne représente : de quoi la cocher, la reporter, l'ouvrir.
public struct LHTaskRef: Equatable, Sendable {
    public var id: String
    /// Adresse du mail d'origine (`message://…`) ; nil si la tâche n'en vient pas, ou si elle est masquée.
    public var mailLink: String?
    /// Tirée d'un mail : « Pas pertinent » est proposé.
    public var fromMail: Bool
    /// Portal sait cocher et reporter : le rond et le menu s'affichent.
    public var actionable: Bool
    /// Cochée à l'instant (le rond se remplit avant que Portal ait confirmé).
    public var done: Bool
    /// Toucher la ligne l'ouvre (jamais une tâche de mail masquée : son titre est caché).
    public var canOpen: Bool

    public init(
        id: String, mailLink: String? = nil, fromMail: Bool = false, actionable: Bool = false, done: Bool = false,
        canOpen: Bool = true
    ) {
        self.id = id
        self.mailLink = mailLink
        self.fromMail = fromMail
        self.actionable = actionable
        self.done = done
        self.canOpen = canOpen
    }
}

/// Une ligne d'une carte-liste : heure (ou jour), titre, liste d'origine.
public struct LHRow: Equatable, Sendable {
    public var time: String
    public var timeTone: LHTone
    public var title: String
    public var list: String?
    public var detail: String?
    public var detailTone: LHTone
    /// Titre sur deux lignes au plus, détail dessous (tâches de mails) ; sinon tout tient sur une ligne.
    public var stacked: Bool
    /// Toucher la ligne ouvre l'app Calendrier.
    public var opensCalendar: Bool
    /// La tâche derrière la ligne (échéance, tâche de mail) ; nil pour un rendez-vous.
    public var task: LHTaskRef?
    /// Ligne d'un groupe déplié : légèrement en retrait.
    public var indented: Bool
    /// Échéance d'école : pas une tâche (ni rond ni menu), mais une ligne qui s'ouvre sur son mail.
    public var isSchool: Bool
    /// Adresse du mail d'une ligne qui n'est pas une tâche (échéance d'école) ; nil si masquée ou absente.
    public var openLink: String?
    public init(
        time: String = "", timeTone: LHTone = .normal, title: String, list: String? = nil, detail: String? = nil,
        detailTone: LHTone = .faint, stacked: Bool = false, opensCalendar: Bool = false,
        task: LHTaskRef? = nil, indented: Bool = false, isSchool: Bool = false, openLink: String? = nil
    ) {
        self.isSchool = isSchool
        self.openLink = openLink
        self.indented = indented
        self.task = task
        self.opensCalendar = opensCalendar
        self.stacked = stacked
        self.time = time
        self.timeTone = timeTone
        self.title = title
        self.list = list
        self.detail = detail
        self.detailTone = detailTone
    }
}

/// Un élément d'une carte-liste : un en-tête de groupe, une ligne, ou « + N autres ».
public enum LHListItem: Equatable, Sendable {
    case header(String, tone: LHTone)
    case row(LHRow)
    /// Une ligne de groupe : des tâches de mails du même expéditeur, repliées ou dépliées dessous.
    case group(LHMailGroup)
    case more(String)
}

/// L'en-tête d'un groupe de tâches de mails : la source commune et le nombre de tâches.
public struct LHMailGroup: Equatable, Sendable {
    /// Clé stable (source sans casse ni accents) : c'est elle que le store retient pour « déplié ».
    public var key: String
    public var source: String
    public var count: Int
    public var expanded: Bool
    public init(key: String, source: String, count: Int, expanded: Bool) {
        self.key = key
        self.source = source
        self.count = count
        self.expanded = expanded
    }
}

/// Le prochain rendez-vous, prêt à dessiner.
public struct LHNext: Equatable, Sendable {
    public var status: String
    public var statusTone: LHTone
    public var time: String
    public var title: String
    public var place: String?
    public var leave: String?
    public var leaveLate: Bool
    public var sheetReady: Bool
}

/// Ce que dessine une carte.
public enum LHCardKind: Equatable, Sendable {
    case next(LHNext)
    /// Des lignes (rendez-vous à suivre, échéances, validités, tâches de mails).
    case list([LHListItem])
    /// Un grand chiffre (ou mot) avec une ligne de détail.
    case stat(value: String, detail: String?, detailTone: LHTone)
    /// Une phrase seule.
    case text(String)
    /// Un titre et une explication : un état (pas appairé, injoignable…).
    case message(title: String, body: String)
    /// Une petite note sans cadre, en pied de page.
    case note(String)
    /// Une proposition de la page « À caser ».
    case proposal(LHProposalCard)
    /// La liste du jour des habitudes.
    case habits(LHHabitsCard)
    /// La question du jour.
    case question(LHQuestionCard)
    /// Le message du dernier geste, sans cadre.
    case feedback(LHFeedbackLine)
    /// La frise d'aujourd'hui (page « Calendrier »).
    case timeline(LHTimeline)
    /// Le bandeau « Doublons » de la page Courrier.
    case duplicates(LHDuplicatesCard)
    /// Le bandeau « Mails envoyés » de la page Courrier.
    case sent(LHSentCard)
}

/// Une carte du tiroir : ce qu'elle montre, sa taille et sa hauteur (calculée du contenu, comme `DrawerSizing`).
public struct LHCard: Equatable, Sendable {
    public var label: String
    /// Mention à droite du libellé (« vu à 15:40 ») quand Portal ne répond plus.
    public var seen: String?
    public var kind: LHCardKind
    public var size: DrawerCardSize
    public var height: CGFloat
    /// Toucher la carte emmène sur cette page du tiroir (identifiant de page).
    public var opensPage: String?

    public init(label: String, seen: String? = nil, kind: LHCardKind, size: DrawerCardSize = .wide) {
        self.label = label
        self.seen = seen
        self.kind = kind
        self.size = size
        self.height = LHSizing.height(of: kind, size: size)
    }
}

/// Hauteurs des cartes de Lighthouse. Les vues posent des hauteurs fixes égales à ces constantes.
public enum LHSizing {
    public static let chrome = DrawerSizing.cardChrome
    public static let small = DrawerSizing.smallCard
    public static let statusLine: CGFloat = 16
    public static let mainRow: CGFloat = 32
    public static let leaveRow: CGFloat = 18
    public static let sheetRow: CGFloat = 14
    public static let nextSpacing: CGFloat = 6
    public static let headerLine: CGFloat = 16
    public static let rowLine: CGFloat = 22
    public static let stackedRowLine: CGFloat = 46
    public static let moreLine: CGFloat = 14
    public static let listSpacing: CGFloat = 6
    public static let noteLine: CGFloat = 16
    public static let messageBody: CGFloat = 16 + 4 + 3 * 15
    public static let textLine: CGFloat = 22
    // Propositions, habitudes, question : lignes fixes, comme le reste.
    public static let proposalTitle: CGFloat = 20
    public static let proposalLine: CGFloat = 16
    public static let proposalSmall: CGFloat = 14
    public static let proposalSpacing: CGFloat = 6
    public static let buttonRow: CGFloat = 26
    public static let quietRow: CGFloat = 18
    public static let habitTitle: CGFloat = 20
    public static let habitWeek: CGFloat = 14
    public static let habitGoal: CGFloat = 12
    public static let habitSpacing: CGFloat = 5
    public static let habitRowGap: CGFloat = 12
    public static let questionText: CGFloat = 18
    public static let feedbackLine: CGFloat = 24
    // Frise : une ligne par journée entière, un écart avant l'échelle des heures, une hauteur minimale de bloc.
    public static let bannerLine: CGFloat = 16
    public static let bannerGap: CGFloat = 8
    public static let minBlock: CGFloat = 18
    /// Marge au-dessus de la première heure de la frise (son libellé « 10:00 » dépasse de la ligne).
    public static let friezeInset: CGFloat = 10

    static func height(of kind: LHCardKind, size: DrawerCardSize) -> CGFloat {
        switch kind {
        case .next(let n):
            var h = statusLine + nextSpacing + mainRow
            if n.leave != nil { h += nextSpacing + leaveRow }
            if n.sheetReady { h += nextSpacing + sheetRow }
            return chrome + h
        case .list(let items): return chrome + listHeight(items)
        case .stat: return small
        case .text: return chrome + textLine
        case .message: return chrome + messageBody
        case .note: return noteLine
        case .proposal(let p): return chrome + p.contentHeight
        case .habits(let h): return chrome + h.contentHeight
        case .question(let q): return chrome + q.contentHeight
        case .feedback: return feedbackLine
        case .timeline(let t): return chrome + t.contentHeight
        case .duplicates(let d): return chrome + d.contentHeight
        case .sent(let s): return chrome + s.contentHeight
        }
    }

    static func itemHeight(_ item: LHListItem) -> CGFloat {
        switch item {
        case .header: headerLine
        case .row(let r): r.stacked ? stackedRowLine : rowLine
        case .group: rowLine
        case .more: moreLine
        }
    }

    static func listHeight(_ items: [LHListItem]) -> CGFloat {
        guard !items.isEmpty else { return textLine }
        return items.reduce(0) { $0 + itemHeight($1) } + listSpacing * CGFloat(items.count - 1)
    }
}

/// Le choix des cartes de chaque page, à partir de la photo, de l'état de la connexion et de la discrétion.
/// Pur : l'heure, le calendrier et la langue sont donnés.
public enum LHPlan {
    /// L'identifiant de la page « Échéances » (le contrat) : l'Aperçu y mène.
    public static let duesPageID = "echeances"

    public struct Context: Sendable {
        public var snapshot: LHSnapshot?
        public var status: FeedStatus
        public var privacy: LHPrivacy
        public var now: Date
        public var availableHeight: CGFloat
        public var calendar: Calendar
        public var locale: Locale
        /// Portal sait recevoir des gestes (capacité « gestes », connexion vivante) : sinon, pas de boutons d'écriture.
        public var gestures: Bool
        /// Le message du dernier geste, et le ↶ qui le défait.
        public var feedback: LHFeedback?
        /// Portal sait cocher et reporter les tâches (capacité « taches », connexion vivante).
        public var tasks: Bool
        /// Tâches cochées à l'instant, pas encore confirmées : leur rond est déjà rempli.
        public var completing: Set<String>
        /// Groupes de tâches de mails dépliés (clés de `LHMailGroup`), en mémoire seulement.
        public var expandedMailGroups: Set<String>
        /// Portal sait regrouper les doublons (capacité « doublons », connexion vivante).
        public var duplicates: Bool
        /// Le bandeau « Doublons » est déplié (en mémoire seulement).
        public var expandedDuplicates: Bool
        /// Groupes de doublons dont un geste attend la réponse de Portal.
        public var busyDuplicates: Set<String>
        /// Position du groupe de doublons montré (bornée par le plan).
        public var duplicatesIndex: Int
        /// Portal lit les mails envoyés (capacité « envoyes », connexion vivante).
        public var sent: Bool
        /// Le bandeau « Mails envoyés » est déplié (en mémoire seulement).
        public var expandedSent: Bool
        /// Éléments des mails envoyés dont un geste attend la réponse de Portal.
        public var busySent: Set<String>
        /// Position de l'élément des mails envoyés montré (bornée par le plan).
        public var sentIndex: Int

        public init(
            snapshot: LHSnapshot?, status: FeedStatus, privacy: LHPrivacy = .open, now: Date,
            availableHeight: CGFloat = 700, calendar: Calendar = .current, locale: Locale = .current,
            gestures: Bool = true, feedback: LHFeedback? = nil, tasks: Bool = true, completing: Set<String> = [],
            expandedMailGroups: Set<String> = [], duplicates: Bool = false, expandedDuplicates: Bool = false,
            busyDuplicates: Set<String> = [], duplicatesIndex: Int = 0, sent: Bool = false, expandedSent: Bool = false,
            busySent: Set<String> = [], sentIndex: Int = 0
        ) {
            self.sent = sent
            self.expandedSent = expandedSent
            self.busySent = busySent
            self.sentIndex = sentIndex
            self.duplicatesIndex = duplicatesIndex
            self.duplicates = duplicates
            self.expandedDuplicates = expandedDuplicates
            self.busyDuplicates = busyDuplicates
            self.expandedMailGroups = expandedMailGroups
            self.tasks = tasks
            self.completing = completing
            self.gestures = gestures
            self.feedback = feedback
            self.snapshot = snapshot
            self.status = status
            self.privacy = privacy
            self.now = now
            self.availableHeight = availableHeight
            self.calendar = calendar
            self.locale = locale
        }

        /// « vu à 15:40 » sur chaque carte quand Portal ne répond plus.
        var seen: String? {
            if case .offline(let last) = status { return Freshness.seenAt(last, calendar: calendar) }
            return nil
        }
    }

    // MARK: Tâches

    /// La cible d'une ligne de tâche ; nil sans identifiant. `mailLink` n'est gardé que s'il est lisible et que rien
    /// n'est masqué.
    static func taskRef(id: String, mailLink: String?, fromMail: Bool, _ c: Context) -> LHTaskRef? {
        guard !id.isEmpty else { return nil }
        let masked = c.privacy.maskReason != nil
        return LHTaskRef(
            id: id, mailLink: masked ? nil : mailLink, fromMail: fromMail, actionable: c.tasks,
            done: c.completing.contains(id), canOpen: !(fromMail && masked))
    }

    /// Le message du dernier geste (et son ↶) en tête d'une page, qui rend sa place au reste. Sans cartes, rien.
    static func withFeedback(_ c: Context, _ build: (Context) -> [LHCard]) -> [LHCard] {
        guard let line = feedbackCards(c).first else { return build(c) }
        var inner = c
        inner.availableHeight -= line.height + DrawerLayout.spacing
        let cards = build(inner)
        return cards.isEmpty ? [] : [line] + cards
    }

    // MARK: États sans photo

    /// La carte d'un état qui empêche d'avoir une photo (pas appairé, jeton refusé, contrat, pas de réponse).
    /// Nil quand une photo existe : les cartes de la page s'affichent, datées si Portal ne répond plus.
    static func stateCards(_ c: Context) -> [LHCard]? {
        switch c.status {
        case .notPaired:
            return [
                LHCard(
                    label: String(localized: "Lighthouse"),
                    kind: .message(
                        title: String(localized: "Pas encore appairé"),
                        body: String(
                            localized:
                                "Ouvre les réglages, onglet Lighthouse, et saisis le code à 8 caractères affiché par Portal."
                        )))
            ]
        case .unauthorized:
            return [
                LHCard(
                    label: String(localized: "Lighthouse"),
                    kind: .message(
                        title: String(localized: "Appairage à refaire"),
                        body: String(
                            localized:
                                "Portal ne reconnaît plus ce Mac. Demande un nouveau code à Portal et saisis-le dans les réglages."
                        )))
            ]
        case .incompatible:
            return [
                LHCard(
                    label: String(localized: "Lighthouse"),
                    kind: .message(
                        title: String(localized: "Version non prise en charge"),
                        body: String(
                            localized:
                                "Portal ne sert plus la version de l'API que cette version de Lighthouse comprend."
                        )))
            ]
        case .loading where c.snapshot == nil:
            return [
                LHCard(label: String(localized: "Lighthouse"), kind: .text(String(localized: "Lecture de Portal…")))
            ]
        case .unreachable where c.snapshot == nil, .offline where c.snapshot == nil:
            return [
                LHCard(
                    label: String(localized: "Lighthouse"),
                    kind: .message(
                        title: String(localized: "Portal injoignable"),
                        body: String(
                            localized:
                                "Lighthouse ne trouve pas Portal sur ce Mac. La page se met à jour dès qu'il répond."
                        )))
            ]
        default:
            return nil
        }
    }

    /// Notes de pied de page communes : Portal muet, agenda ancien, contrat plus récent.
    static func footerNotes(_ c: Context) -> [LHCard] {
        var notes: [String] = []
        switch c.status {
        case .offline, .unreachable: notes.append(String(localized: "Le cerveau ne répond pas · Phare continue seul"))
        default: break
        }
        if let s = c.snapshot {
            if let n = Freshness.agendaNote(s, now: c.now, calendar: c.calendar) { notes.append(n) }
            if s.isFromNewerContract {
                notes.append(String(localized: "Contrat de Portal plus récent : détails manquants"))
            }
        }
        return notes.map { LHCard(label: "", kind: .note($0)) }
    }
}
