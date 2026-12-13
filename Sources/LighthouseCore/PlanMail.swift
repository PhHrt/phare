import Foundation

extension LHPlan {
    /// Cartes de la page « Courrier » : deux compteurs sur 24 h, puis les tâches tirées des mails (titres seulement,
    /// jamais d'objet ni d'expéditeur). Les titres `sensible` sont remplacés par leur nombre quand il faut masquer.
    /// Sans photo : rien.
    public static func mail(_ c: Context) -> [LHCard] {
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
        let shown = mail.tasks.filter { !(masking && $0.isSensitive) }
        let hidden = mail.tasks.count - shown.count
        let label = String(localized: "Tâches tirées des mails")
        if !shown.isEmpty {
            let items = shown.map { t -> LHListItem in
                .row(
                    LHRow(
                        title: MailTitle.clean(t.title),
                        detail: LHFormat.dueNote(t.due, calendar: c.calendar, locale: c.locale), stacked: true))
            }
            for (i, part) in LHSizing.chunks(items, maxHeight: c.availableHeight - LHSizing.small).enumerated() {
                cards.append(
                    LHCard(label: i == 0 ? label : String(localized: "\(label) (suite)"), seen: seen, kind: .list(part))
                )
            }
        }
        if hidden > 0 {
            let why =
                c.privacy.maskReason == .screenSharing
                ? String(localized: "masquées pendant le partage d'écran")
                : String(localized: "masquées en mode discret")
            cards.append(
                LHCard(
                    label: label, seen: seen,
                    kind: .text(String(localized: "\(hidden) tâches de mails — \(why)"))))
        }
        if mail.tasks.isEmpty {
            cards.append(
                LHCard(label: label, seen: seen, kind: .text(String(localized: "Rien ne t'attend dans tes mails."))))
        } else if !shown.isEmpty {
            cards.append(
                LHCard(label: "", kind: .note(String(localized: "Ni objets ni expéditeurs : seulement les tâches."))))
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
