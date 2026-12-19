import Foundation

/// Ce qui se passe dans le tiroir, sans aucun contenu : une ouverture, ou une page qui est restée affichée.
/// Le socle l'émet (`PhareHost.onDrawerEvent`) ; c'est l'édition qui décide quoi en faire.
public enum DrawerEvent: Equatable, Sendable {
    case opened
    case pageShown(DrawerPageID)
}

/// Décide quand une page compte comme « vue » : affichée au moins `threshold` secondes pendant que le tiroir est
/// ouvert, une seule fois par affichage. Pur : l'horloge est passée en paramètre, la minuterie est celle de l'appelant.
public struct DrawerUsageTracker: Sendable {
    public static let defaultThreshold: TimeInterval = 1

    private let threshold: TimeInterval
    private var isOpen = false
    private var suspended = false
    private var page: DrawerPageID?
    private var since: Date?
    private var counted = false

    public init(threshold: TimeInterval = DrawerUsageTracker.defaultThreshold) {
        self.threshold = threshold
    }

    /// Le tiroir s'ouvre sur `page`. Retourne l'événement d'ouverture.
    public mutating func open(page: DrawerPageID, now: Date) -> DrawerEvent {
        isOpen = true
        show(page: page, now: now)
        return .opened
    }

    /// Une autre section est affichée (un changement de sous-page ne passe pas ici). Sans effet si c'est la même.
    public mutating func show(page: DrawerPageID, now: Date) {
        guard isOpen, page != self.page else { return }
        self.page = page
        since = now
        counted = false
    }

    /// Pendant l'édition de l'Aperçu (ou une capture) rien ne compte ; en sortir repart de zéro.
    public mutating func setSuspended(_ value: Bool, now: Date) {
        guard value != suspended else { return }
        suspended = value
        since = now
        counted = false
    }

    /// Fermer annule le compte en attente.
    public mutating func close() {
        isOpen = false
        page = nil
        since = nil
        counted = false
    }

    /// La page affichée est-elle restée assez longtemps ? Retourne l'événement une seule fois par affichage.
    public mutating func due(now: Date) -> DrawerEvent? {
        guard isOpen, !suspended, !counted, let page, let since, now.timeIntervalSince(since) >= threshold
        else { return nil }
        counted = true
        return .pageShown(page)
    }

    /// Délai avant la prochaine échéance possible (nil : rien en attente).
    public func delayUntilDue(now: Date) -> TimeInterval? {
        guard isOpen, !suspended, !counted, let since else { return nil }
        return max(0, threshold - now.timeIntervalSince(since))
    }
}
