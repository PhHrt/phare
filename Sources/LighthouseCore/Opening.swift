import Foundation

/// Où mène un toucher sur une ligne de tâche : une adresse à ouvrir et, si le système ne sait pas l'ouvrir, l'app à
/// lancer à la place. Pur : l'appel au système reste dans l'édition.
public struct LHOpenPlan: Equatable, Sendable {
    public var url: URL
    /// L'app (identifiant de bundle) à ouvrir quand `url` n'est pas ouvrable.
    public var fallbackBundleID: String?

    public static let remindersBundleID = "com.apple.reminders"
}

public enum LHItemOpening {
    /// L'adresse d'un mail, seulement si son schéma est exactement `message` (Portal ne nous fait ouvrir que Mail).
    public static func mailURL(_ link: String?) -> URL? {
        guard let link, let url = URL(string: link), url.scheme == "message" else { return nil }
        return url
    }

    private static let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

    /// L'adresse d'un rappel dans l'app Rappels.
    public static func reminderURL(id: String) -> URL? {
        guard !id.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = "x-apple-reminderkit"
        parts.host = "REMCDReminder"
        parts.percentEncodedPath = "/" + (id.addingPercentEncoding(withAllowedCharacters: unreserved) ?? id)
        return parts.url
    }

    /// Ce que fait un toucher sur une ligne qui n'est pas une tâche (échéance d'école) : son mail, si le lien est valide.
    public static func plan(mailLink: String?) -> LHOpenPlan? {
        mailURL(mailLink).map { LHOpenPlan(url: $0, fallbackBundleID: nil) }
    }

    /// Ce que fait un toucher sur la ligne : le mail d'origine s'il y en a un, sinon le rappel (avec l'app Rappels en
    /// repli). Nil quand la ligne ne s'ouvre pas.
    public static func plan(for task: LHTaskRef) -> LHOpenPlan? {
        guard task.canOpen else { return nil }
        if let mail = mailURL(task.mailLink) { return LHOpenPlan(url: mail, fallbackBundleID: nil) }
        guard let reminder = reminderURL(id: task.id) else { return nil }
        return LHOpenPlan(url: reminder, fallbackBundleID: LHOpenPlan.remindersBundleID)
    }
}
