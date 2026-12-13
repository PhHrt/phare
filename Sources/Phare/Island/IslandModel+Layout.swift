import AppKit
import PhareCore
import SwiftUI

extension IslandModel {
    /// Taille de la forme noire (sans les « ailettes » du haut) pour le mode courant.
    var islandSize: CGSize {
        let n = notch
        switch mode {
        case .idle:
            return CGSize(width: n.width, height: n.height)
        case .compact:
            if toast == nil, levelHUD != nil {
                return CGSize(width: n.width + 2 * Layout.compactWing, height: n.height + Layout.levelBar)
            }
            let lyricsWidth = showsCompactLyrics ? Layout.compactLyricsWidth : 0
            return CGSize(
                width: max(n.width + 2 * Layout.compactWing, lyricsWidth),
                height: n.height + (showsCompactLyrics ? Layout.lyricLine : 0))
        case .expanded where editingGeneral:
            return CGSize(
                width: max(n.width + 2 * Layout.compactWing, wideWidth),
                height: n.height + Layout.wideTop + Layout.generalEditor + Layout.wideBottom)
        case .expanded where onboarding != nil:
            return CGSize(
                width: max(n.width + 2 * Layout.compactWing, wideWidth),
                height: n.height + Layout.wideTop + onboardingHeight + Layout.pageDots + Layout.wideBottom)
        case .expanded:
            let dots: CGFloat = pages.count > 1 && textEntry != .clipboard ? Layout.pageDots : 0
            return CGSize(
                width: max(n.width + 2 * Layout.compactWing, expandedWidth),
                height: n.height + Layout.wideTop + widePageHeight + dots + Layout.wideBottom)
        case .prompter:
            return CGSize(
                width: max(n.width + 2 * Layout.compactWing, Layout.prompterWidth),
                height: n.height + Layout.prompterHeight)
        }
    }

    /// Largeur maximale de l'île ouverte (selon l'écran).
    var wideWidth: CGFloat { CGFloat(IslandPages.width(forScreenWidth: Double(screenWidth))) }

    /// Largeur minimale : la barre du haut doit tenir (les deux côtés de l'encoche ont la même largeur, celle du
    /// plus rempli), et jamais moins de 500 points pour garder une silhouette stable (choix de Paul).
    var minimumWideWidth: CGFloat {
        let wing = max(statusLeftWidth, statusRightWidth)
        return max(500, 2 * wing + notch.width + 16 + 2 * Layout.wingInset)
    }

    /// Largeur de l'île ouverte : celle de la page Général affichée (ses colonnes, sans les étirer), entre le
    /// minimum et le maximum. Les autres pages, la saisie et les cartes gardent la largeur maximale.
    var expandedWidth: CGFloat {
        guard case .general(let i) = currentPage, textEntry == nil, !cameraPreviewOn,
            !(i == 0 && claudeInline && pendingPermission != nil)
        else { return wideWidth }
        let slots = generalColumnPages
        guard slots.indices.contains(i) else { return max(minimumWideWidth, min(wideWidth, minimumWideWidth)) }
        let content =
            slots[i].reduce(0) { $0 + CGFloat($1.points) }
            + CGFloat(max(slots[i].count - 1, 0)) * CGFloat(IslandPages.columnSpacing + 0.5)
        return min(wideWidth, max(minimumWideWidth, content + 2 * Layout.wideInset))
    }

    /// Une colonne a-t-elle quelque chose à montrer en ce moment ? Seulement si sa fonction est placée dans l'île
    /// (une fonction du tiroir ou masquée ne montre rien ici ; sa colonne reste dans la disposition).
    func isColumnShown(_ c: GeneralLayout.Column) -> Bool {
        switch c.kind {
        case .music: isShownInIsland(.music) && nowPlaying != nil
        case .today:
            isPlaced(.agenda, in: .island)
                && ((c.shows(.meeting) && agendaEvent != nil)
                    || (c.shows(.flight) && Prefs.flightWeather && flight != nil))
        case .reminders: isPlaced(.agenda, in: .island) && !agendaTasks.isEmpty
        case .shortcuts: isShownInIsland(.shortcuts) && !Prefs.shortcuts.isEmpty
        case .mac:
            (isShownInIsland(.macStats) && !c.contents.isDisjoint(with: [.cpu, .memory, .network]))
                || (isPlaced(.agents, in: .island) && c.shows(.quota) && claudeUsage?.fiveHour != nil)
        // Jusqu'à 3 sessions, elles tiennent dans une colonne ; au-delà, elles ont leur page.
        case .sessions:
            isPlaced(.agents, in: .island) && activityVisible && agentSessions.count <= IslandPages.sessionsInColumn
        // Rien à montrer tant que l'étagère est vide ou que rien n'a été copié (comme les rappels).
        case .shelf: isShownInIsland(.shelf) && !shelfItems.isEmpty
        case .clipboard: isShownInIsland(.clipboard) && !clipboardItems.isEmpty
        }
    }

    /// Pages du Général : celles choisies par l'utilisateur, sans les colonnes qui n'ont rien à montrer ;
    /// les colonnes peu remplies s'empilent quand la page manque de largeur (voir GeneralLayout.slots).
    var generalColumnPages: [[GeneralLayout.Slot]] {
        generalLayout.slots(
            where: isColumnShown, available: Double(wideWidth - 2 * Layout.wideInset),
            height: { Double(self.columnHeight($0)) })
    }

    var portalRecent: Bool {
        Prefs.portalInIsland && PortalService.shared.recent.map { Date().timeIntervalSince($0.date) < 15 * 60 } ?? false
    }

    var pages: [IslandPage] {
        IslandPages.pages(
            generalCount: generalColumnPages.count, claudeWaiting: pendingPermission != nil && !claudeInline,
            hasAgents: isPlaced(.agents, in: .island) && activityVisible
                && agentSessions.count > IslandPages.sessionsInColumn)
    }

    var currentPage: IslandPage { IslandPages.resolve(page, in: pages) }

    func showPage(_ target: IslandPage) {
        guard target != currentPage else { return }
        let all = pages
        pageStep = (all.firstIndex(of: target) ?? 0) >= (all.firstIndex(of: currentPage) ?? 0) ? 1 : -1
        page = target
    }

    func showPage(step: Int) {
        showPage(IslandPages.neighbor(of: currentPage, step: step, in: pages))
    }

    var onboardingHeight: CGFloat {
        switch onboarding?.step {
        case .features: Layout.onboardingFeatures
        default: Layout.onboardingPage
        }
    }

    /// Hauteur d'une colonne, titre compris.
    func columnHeight(_ c: GeneralLayout.Column) -> CGFloat {
        let title: CGFloat = 21
        switch c.kind {
        case .music:
            return 100
        case .today:
            let event: CGFloat = c.shows(.meeting) && agendaEvent != nil ? 34 : 0
            let flight: CGFloat = c.shows(.flight) && Prefs.flightWeather && flight != nil ? 48 : 0
            return title + event + flight + (event > 0 && flight > 0 ? 8 : 0)
        case .reminders:
            return title + CGFloat(min(agendaTasks.count, 3)) * 24 + (agendaTasks.count > 3 ? 16 : 0)
        case .shortcuts:
            return title + CGFloat(min(Prefs.shortcuts.count, 3)) * 29
        case .mac:
            // Une jauge par ligne (22 points, 4 d'écart) : processeur, mémoire, quota 5 h, réseau.
            let stats = isShownInIsland(.macStats) ? c.contents.intersection([.cpu, .memory, .network]).count : 0
            let quota = isPlaced(.agents, in: .island) && c.shows(.quota) && claudeUsage?.fiveHour != nil
            let rows = stats + (quota ? 1 : 0)
            return title + CGFloat(rows) * 22 + CGFloat(max(rows - 1, 0)) * 4
        case .sessions:
            return title + CGFloat(min(agentSessions.count, IslandPages.sessionsInColumn)) * 26
        case .shelf:
            return FilesColumnSizing.shelf(files: shelfItems.count)
        case .clipboard:
            return FilesColumnSizing.clipboard(items: clipboardItems.count)
        }
    }

    /// Hauteur d'une page Général : celle de sa place la plus haute (deux colonnes empilées comptent ensemble).
    func generalHeight(_ slots: [GeneralLayout.Slot]) -> CGFloat {
        let heights = slots.map { slot in
            slot.columns.map(columnHeight).reduce(0, +) + CGFloat(GeneralLayout.stackGap)
                * CGFloat(max(slot.columns.count - 1, 0))
        }
        return max(heights.max() ?? 0, 44) + 4
    }

    /// Hauteur du contenu de la page courante (sans l'encoche ni les points).
    var widePageHeight: CGFloat {
        // Zone de dépôt (fichier glissé sur l'île) : une bande en haut de la page, sous laquelle la page reste.
        let drop = shelfTargeted ? Layout.dropZone + 10 : 0
        if textEntry == .clipboard { return drop + Layout.clipboardPanel }
        let extra = drop + (textEntry == .inbox ? Layout.quickAddRow : 0) + (cameraPreviewOn ? Layout.cameraPreview : 0)
        switch currentPage {
        case .general(let i):
            let columns = generalColumnPages
            let banner = i == 0 ? claudeBannerHeight : 0
            let body =
                columns.indices.contains(i) ? generalHeight(columns[i]) : (banner > 0 ? 0 : Layout.musicPlaceholder)
            return extra + banner + body
        case .claude:
            if pendingPermission?.isPlan == true { return extra + Layout.widePlan }
            return extra + max(permissionCardHeight - 8, Layout.permissionCard)
        case .agents:
            return extra + CGFloat(agentSessions.count) * Layout.agentLine
        }
    }

    func isVisible(_ section: ExpandedSection) -> Bool {
        switch section {
        case .music: Prefs.showMusic && nowPlaying != nil
        case .agenda: agendaEvent != nil
        case .flight: Prefs.flightWeather && flight != nil
        case .reminders: !agendaTasks.isEmpty
        case .shelf: shelfVisible
        case .portal:
            Prefs.portalInIsland
                && PortalService.shared.recent.map { Date().timeIntervalSince($0.date) < 15 * 60 } ?? false
        case .agents: isPlaced(.agents, in: .island) && activityVisible
        case .shortcuts: Prefs.shortcutsInIsland && !Prefs.shortcuts.isEmpty
        case .claudeUsage: claudeUsage != nil
        case .systemStats: isShownInIsland(.macStats)
        }
    }
}
