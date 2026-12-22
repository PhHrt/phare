import Foundation
import PhareCore

extension LHPlan {
    /// Cartes de la page « Courrier » : deux compteurs sur 24 h, puis les tâches tirées des mails (titres seulement,
    /// jamais d'objet ni d'expéditeur). Les titres `sensible` sont remplacés par leur nombre quand il faut masquer.
    /// Sans photo : rien.
    public static func mail(_ c: Context) -> [LHCard] { withFeedback(c, mailPage) }

    /// Les bandeaux « Doublons » puis « Mails envoyés » en tête (quand ils ont de quoi montrer), qui rendent
    /// exactement leur place au reste de la page.
    private static func mailPage(_ c: Context) -> [LHCard] {
        guard c.snapshot != nil else { return [] }
        let banners = [duplicatesCard(c), sentCard(c)].compactMap { $0 }
        var inner = c
        inner.availableHeight -= banners.reduce(0) { $0 + $1.height + DrawerLayout.spacing }
        return banners + mailCards(inner)
    }

    private static func mailCards(_ c: Context) -> [LHCard] {
        guard let snapshot = c.snapshot else { return [] }
        let seen = c.seen
        let mail = snapshot.mail
        let day = String(localized: "24 dernières heures")
        var cards = [
            LHCard(
                label: String(localized: "Urgents"), seen: seen,
                kind: .stat(value: "\(mail.urgent24h)", detail: day, detailTone: .faint), size: .small),
            LHCard(
                label: String(localized: "Importants"), seen: seen,
                kind: .stat(value: "\(mail.important24h)", detail: day, detailTone: .faint), size: .small),
        ]

        let masking = c.privacy.maskReason != nil
        // Une tâche datée ne vit que dans Échéances : Courrier ne garde que celles sans échéance.
        let undated = mail.tasks.filter { $0.due == nil }
        let shown = undated.filter { !(masking && $0.isSensitive) }
        let hidden = undated.count - shown.count
        let label = String(localized: "Tâches tirées des mails")
        if !shown.isEmpty {
            let items = MailGrouping.items(shown, expanded: c.expandedMailGroups) { t, title, indented in
                LHRow(
                    title: title,
                    detail: LHFormat.dueNote(t.due, calendar: c.calendar, locale: c.locale), stacked: true,
                    task: taskRef(id: t.id, mailLink: t.mailLink, fromMail: true, c), indented: indented)
            }
            // Autant de tâches que la place le permet (après les compteurs et ce qui suit), puis « + N autres ».
            var below: [LHCard] = footerNotes(c)
            if hidden > 0 { below.append(LHCard(label: label, kind: .text(" "))) }
            let room =
                c.availableHeight - LHSizing.small - DrawerLayout.spacing
                - below.reduce(0) { $0 + DrawerLayout.spacing + $1.height }
            cards.append(LHCard(label: label, seen: seen, kind: .list(fit(items, maxHeight: room))))
        }
        if hidden > 0 {
            // Le nombre accorde le nom et « masquée(s) » (« 1 tâche de mails », « 2 tâches de mails »).
            let screen = c.privacy.maskReason == .screenSharing
            let why =
                screen
                ? String(localized: "masquées pendant le partage d'écran")
                : String(localized: "masquées en mode discret")
            let note =
                hidden > 1
                ? String(localized: "\(hidden) tâches de mails — \(why)")
                : screen
                    ? String(localized: "1 tâche de mails — masquée pendant le partage d'écran")
                    : String(localized: "1 tâche de mails — masquée en mode discret")
            cards.append(
                LHCard(
                    label: label, seen: seen,
                    kind: .text(note)))
        }
        if mail.tasks.isEmpty {
            cards.append(
                LHCard(label: label, seen: seen, kind: .text(String(localized: "Rien ne t'attend dans tes mails."))))
        } else if undated.isEmpty {
            cards.append(
                LHCard(
                    label: label, seen: seen, kind: .text(String(localized: "Les tâches datées sont dans Échéances."))))
        }
        return cards + footerNotes(c)
    }
}

/// Titres des tâches tirées des mails : sans l'emoji de tête que Portal y met.
public enum MailTitle {
    public static func clean(_ title: String) -> String {
        let cleaned = String(title.drop { !$0.isLetter && !$0.isNumber }).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? title : cleaned
    }
}
