import AppKit
import PhareCore
import SwiftUI

/// Ouvre le tiroir quand le pointeur reste collé au bord de l'écran, le ferme quand il s'en va ou sur un clic
/// ailleurs. Il se branche sur les moniteurs de souris de l'île (aucun moniteur en plus) ; tant que le tiroir
/// est fermé et le pointeur loin du bord, rien ne se mesure ni ne tourne.
@MainActor
final class DrawerController {
    let model = DrawerModel()
    let panel = DrawerPanel()
    private var dwell = EdgeDwell()
    private var dwellTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    // Compte d'usage (ouvertures, pages vues) : voir `PhareHost.onDrawerEvent`.
    private var usage = DrawerUsageTracker()
    private var usageTask: Task<Void, Never>?
    /// Vrai pendant une capture de débogage : rien ne compte.
    var usageMuted = false { didSet { refreshUsageSuspension() } }
    /// Ouvert par commande de debug : ne se referme ni à la souris ni au clic.
    private var pinned = false
    /// Ouvert par un dépôt de fichier : reste ouvert jusqu'à ce que le pointeur y soit entré puis sorti (3 s au moins).
    private var dropHold: DropHold?
    private var dropHoldTask: Task<Void, Never>?
    /// App au premier plan avant une recherche, à qui on rend le clavier ensuite.
    private var previousApp: NSRunningApplication?
    /// Balayage à deux doigts sur le tiroir ouvert : page suivante ou précédente.
    private var swipe = IslandSwipe()
    private var scrollMonitor: Any?
    private var screenFrame: NSRect = .zero
    /// Le verre (hauteur du contenu, centré, gardé dans l'écran) : ce qui compte pour le pointeur et les clics.
    private var drawerFrame: NSRect { model.glassFrame }

    var windowNumber: Int { panel.windowNumber }
    /// Ouvert (ou en train de s'ouvrir) : vrai de `open` jusqu'à `close`.
    private var isOpen = false

    /// Les données de l'app (agenda, agents, mesures…) : le tiroir les lit, il n'a pas de provider à lui.
    let islandModel: IslandModel

    init(sharing island: IslandPanelController, islandModel: IslandModel) {
        self.islandModel = islandModel
        // Même hôte que l'île (taille imposée par la fenêtre, premier clic accepté).
        let host = DrawerHostingView(
            rootView: DrawerRoot().environment(model).environment(islandModel)
                .environment(\.phareTheme, PhareHost.theme))
        host.glassRect = { [model] in model.glassFrame }
        host.frame = panel.contentRect(forFrameRect: panel.frame)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        island.onPointerMoved = { [weak self] in self?.pointerMoved() }
        island.onMouseDown = { [weak self] in self?.mouseDown() }
        model.requestClose = { [weak self] in self?.close() }
        model.onSectionChange = { [weak self] page in
            guard let self else { return }
            self.usage.show(page: page, now: Date())
            self.scheduleUsageCheck()
        }
        model.onEditingChange = { [weak self] _ in self?.refreshUsageSuspension() }
        islandModel.openLibraryDrawer = { [weak self] in self?.showLibrary() }
        PhareHost.drawerPageRequest = { [weak self] page in self?.showPage(page) }
        // La fenêtre reste toujours posée, vide et transparente aux clics quand le tiroir est fermé (comme l'île) :
        // une fenêtre retirée puis remise réapparaît parfois sur un autre bureau quand des apps sont en plein écran.
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        // Changement de bureau : on la remet devant, sur le bureau qu'on regarde.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panel.orderFrontRegardless() }
        }
        followSearch()
        followSwipes()
        // La fenêtre perd le clavier d'elle-même (autre app au premier plan) : la recherche est finie.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main)
        { [weak self] _ in
            MainActor.assumeIsolated { self?.model.searching = false }
        }
    }

    // MARK: Clavier

    /// Suit `model.needsKeyboard` : la fenêtre prend le clavier tant que la recherche ou l'édition en a besoin, le rend ensuite.
    private func followSearch() {
        let searching = withObservationTracking {
            model.needsKeyboard
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.followSearch() }
        }
        if searching {
            guard isOpen, !panel.acceptsKeyboard else {
                if !isOpen {
                    model.searching = false
                    model.finishEditing()
                }
                return
            }
            // Le clavier va à l'app active : Phare passe au premier plan le temps de la recherche, puis rend la main.
            let front = NSWorkspace.shared.frontmostApplication
            previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
            panel.acceptsKeyboard = true
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
            model.keyboardActive = true
        } else if panel.acceptsKeyboard {
            panel.acceptsKeyboard = false
            model.keyboardActive = false
            panel.resignKey()
            panel.orderFrontRegardless()
            if let previousApp, !previousApp.isTerminated {
                previousApp.activate()
            } else {
                NSApp.deactivate()
            }
            previousApp = nil
        }
    }

    // MARK: Balayage

    /// Deux doigts vers la gauche ou la droite sur le tiroir ouvert : page suivante ou précédente. Le défilement
    /// vertical (Bibliothèque) passe tel quel ; seul un balayage horizontal reconnu est consommé.
    private func followSwipes() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            guard event.hasPreciseScrollingDeltas else { return event }
            let phase: IslandSwipe.Phase? =
                event.phase.contains(.began)
                ? .began
                : (event.phase.contains(.ended) || event.phase.contains(.cancelled))
                    ? .ended
                    : event.phase.contains(.changed) ? .changed : nil
            // L'inertie après le lever des doigts n'a pas de phase : elle n'est pas un geste.
            guard let phase else { return event }
            let finger = IslandSwipe.fingerDelta(
                scrollX: event.scrollingDeltaX, scrollY: event.scrollingDeltaY,
                natural: event.isDirectionInvertedFromDevice)
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isOpen, !self.model.editingOverview,
                    self.drawerFrame.contains(NSEvent.mouseLocation)
                else {
                    self?.swipe.reset()
                    return false
                }
                guard let direction = self.swipe.feed(dx: finger.dx, dy: finger.dy, phase: phase) else { return false }
                return self.turnPage(direction)
            }
            return consumed ? nil : event
        }
    }

    /// Passe à la page voisine ; faux si le geste ne change rien (vertical, ou déjà au bout).
    private func turnPage(_ direction: IslandSwipe.Direction) -> Bool {
        let pages = DrawerCards.pages(
            island: islandModel, now: Date(),
            availableHeight: max(0, model.fullFrame.height - DrawerView.chrome),
            libraryContent: model.libraryContentHeight)
        let current = DrawerPageView.currentIndex(in: pages, section: model.page, subpage: model.subpage)
        guard let target = DrawerPaging.target(current: current, count: pages.count, swipe: direction) else {
            return false
        }
        model.page = pages[target].sections[0]
        model.subpage = pages[target].index
        return true
    }

    // MARK: Souris

    private func pointerMoved() {
        let p = NSEvent.mouseLocation
        if isOpen {
            // La fenêtre fait toute la hauteur : hors du verre, les clics vont aux apps dessous.
            let overGlass = drawerFrame.contains(p)
            if panel.ignoresMouseEvents == overGlass { panel.ignoresMouseEvents = !overGlass }
            guard !pinned else { return }
            let inside = DrawerGeometry.hitRect(frame: drawerFrame, screen: screenFrame, side: model.side).contains(p)
            // Ouvert par un dépôt : on laisse le temps de venir le voir.
            if var hold = dropHold {
                let close = hold.shouldClose(pointerInside: inside, now: ProcessInfo.processInfo.systemUptime)
                dropHold = close ? nil : hold
                if !close {
                    closeTask?.cancel()
                    closeTask = nil
                    return
                }
            }
            // Pas de fermeture pendant une recherche ni une édition (même pointeur dehors) ; un clic ailleurs ou
            // Échap (recherche) ferme ; en édition, Échap valide.
            if model.needsKeyboard, !inside {
                closeTask?.cancel()
                closeTask = nil
                return
            }
            if inside {
                closeTask?.cancel()
                closeTask = nil
            } else if closeTask == nil {
                closeTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                    self?.close()
                }
            }
            return
        }
        // Le réglage coupe l'ouverture par le bord ; un fichier déposé sur l'île ouvre quand même la Bibliothèque.
        guard Prefs.drawerEnabled else {
            dwellTask?.cancel()
            dwell.reset()
            return
        }
        evaluateDwell(at: p)
    }

    private func evaluateDwell(at p: CGPoint) {
        let side = Prefs.drawerSide
        // Écran sous le pointeur ; la marge d'un point rattrape le bord, que `contains` exclut.
        guard let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(p) }) else {
            dwell.reset()
            dwellTask?.cancel()
            return
        }
        let event = dwell.feed(pointer: p, screen: screen.frame, side: side, now: ProcessInfo.processInfo.systemUptime)
        if event == .open {
            dwellTask?.cancel()
            // Pas par-dessus une app en plein écran (vidéo, présentation). `NSMenu.menuBarVisible()` ne convient
            // pas : pour une app sans barre de menus comme Phare, il répond toujours « cachée ».
            guard !Self.fullScreenAppActive(on: screen) else {
                DebugLog.write("tiroir: refusé (app en plein écran)")
                return
            }
            // Aucune page à montrer (toutes désactivées, ou leurs fonctions ailleurs) : le tiroir ne s'ouvre pas.
            guard let first = DrawerCards.availablePages(island: islandModel).first else {
                DebugLog.write("tiroir: refusé (aucune page)")
                return
            }
            // Ouvert par le bord : toujours sur la première page de l'ordre choisi, pas sur la dernière vue.
            model.page = first
            model.subpage = 0
            open(on: screen, side: side, anchorY: p.y)
        } else if dwell.isTiming {
            // Un pointeur immobile n'envoie plus d'événement : on se réveille à l'échéance. Cette minuterie
            // n'existe que pendant que le pointeur est dans la zone du bord.
            guard dwellTask == nil || dwellTask?.isCancelled == true else { return }
            dwellTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(EdgeDwell.delay * 1000) + 20))
                guard !Task.isCancelled, let self else { return }
                self.dwellTask = nil
                self.evaluateDwell(at: NSEvent.mouseLocation)
            }
        } else {
            dwellTask?.cancel()
            dwellTask = nil
        }
    }

    /// Une carte demande une autre page du tiroir ouvert (si elle est disponible).
    private func showPage(_ page: DrawerPageID) {
        guard isOpen, DrawerCards.availablePages(island: islandModel).contains(page) else { return }
        model.page = page
    }

    private func mouseDown() {
        guard isOpen, !pinned else { return }
        // Les clics dans le tiroir lui-même ne passent pas par ce moniteur global ; on vérifie quand même.
        if !drawerFrame.contains(NSEvent.mouseLocation) { close() }
    }

    // MARK: Ouvrir et fermer

    /// `debug` : épinglé, sur l'écran sous le pointeur sinon l'écran de l'île.
    func open(debug: Bool = false) {
        let p = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.insetBy(dx: -1, dy: -1).contains(p) } ?? IslandScreens.current
        guard let screen else { return }
        open(on: screen, side: Prefs.drawerSide)
        pinned = debug
    }

    /// Après un dépôt de fichier sur l'île : le tiroir s'ouvre là où vit l'étagère (Bibliothèque, ou Aperçu si elle
    /// y est en carte), sur l'écran de l'île et au côté choisi. Il reste ouvert jusqu'à ce que le pointeur y soit entré puis sorti, ou 3 s s'il n'y entre pas.
    func showLibrary() {
        // L'étagère reçoit le fichier où qu'elle soit ; le tiroir ne s'ouvre que si elle y vit et si la
        // Bibliothèque existe (étagère masquée : le dépôt est déjà refusé, rien ne s'ouvre).
        guard islandModel.isShownInDrawer(.shelf) else { return }
        let target: DrawerPageID = islandModel.isShownInLibrary(.shelf) ? .library : .overview
        guard DrawerCards.availablePages(island: islandModel).contains(target)
        else { return }
        model.page = target
        guard !isOpen, let screen = IslandScreens.current else { return }
        open(on: screen, side: Prefs.drawerSide)
        let now = ProcessInfo.processInfo.systemUptime
        dropHold = DropHold(openedAt: now)
        dropHoldTask?.cancel()
        // Un pointeur immobile n'envoie plus d'événement : on se réveille à l'échéance des 3 s.
        dropHoldTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(DropHold.minimum * 1000) + 50))
            guard !Task.isCancelled else { return }
            self?.pointerMoved()
        }
    }

    /// `anchorY` : hauteur d'écran où centrer le tiroir (le pointeur) ; sans elle, le milieu de la zone visible.
    private func open(on screen: NSScreen, side: DrawerSide, anchorY: CGFloat? = nil) {
        guard !isOpen else { return }
        isOpen = true
        // Les mesures (processeur, mémoire, réseau) tournent tant que le tiroir est ouvert.
        islandModel.drawerOpen = true
        PhareHost.drawerOpened()
        let opened = usage.open(page: model.page, now: Date())
        if !usageMuted { PhareHost.onDrawerEvent?(opened) }
        scheduleUsageCheck()
        hideTask?.cancel()
        closeTask?.cancel()
        closeTask = nil
        pinned = false
        screenFrame = screen.frame
        model.visibleFrame = screen.visibleFrame
        model.side = side
        model.anchorY = anchorY ?? screen.visibleFrame.midY
        // La hauteur juste, sans animation, avant que le tiroir ne se montre (les données ont pu changer fermé).
        model.glassHeight = currentGlassHeight()
        panel.ignoresMouseEvents = false
        let margin = DrawerMetrics.shadowMargin
        panel.setFrame(model.fullFrame.insetBy(dx: -margin, dy: -margin), display: false)
        model.mounted = true
        panel.orderFrontRegardless()
        DebugLog.write("tiroir: ouvert (\(side.rawValue))\(panel.isOnActiveSpace ? "" : " hors du bureau actif")")
        model.shown = false
        // Une image à l'état « fermé » d'abord, pour que le glissement parte bien du bord.
        let animation: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.18)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOpen else { return }
            withAnimation(animation) { self.model.shown = true }
        }
    }

    private func refreshUsageSuspension() {
        usage.setSuspended(usageMuted || model.editingOverview, now: Date())
        scheduleUsageCheck()
    }

    /// Réveille le compte à l'échéance de la page affichée, puis émet « page vue » si elle est restée assez longtemps.
    private func scheduleUsageCheck() {
        usageTask?.cancel()
        usageTask = nil
        guard let delay = usage.delayUntilDue(now: Date()) else { return }
        usageTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(delay * 1000) + 20))
            guard !Task.isCancelled, let self else { return }
            if let event = self.usage.due(now: Date()) { PhareHost.onDrawerEvent?(event) }
        }
    }

    /// Hauteur du verre (commune à toutes les pages), avec les données d'aujourd'hui (même calcul que la vue).
    private func currentGlassHeight() -> CGFloat {
        let available = max(0, model.fullFrame.height - DrawerView.chrome)
        let pages = DrawerCards.pages(
            island: islandModel, now: Date(), availableHeight: available,
            libraryContent: model.libraryContentHeight)
        return DrawerCards.glassHeight(pages: pages, availableHeight: available)
    }

    func close() {
        closeTask?.cancel()
        closeTask = nil
        pinned = false
        dwell.reset()
        dropHold = nil
        dropHoldTask?.cancel()
        dropHoldTask = nil
        guard isOpen else { return }
        isOpen = false
        // Le clavier est rendu (voir `followSearch`) et la recherche repart de zéro à la prochaine ouverture.
        model.searching = false
        model.query = ""
        model.finishEditing()
        islandModel.drawerOpen = false
        PhareHost.drawerClosed()
        usage.close()
        usageTask?.cancel()
        usageTask = nil
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .easeIn(duration: 0.2)) { model.shown = false }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, let self, !self.model.shown else { return }
            // Jamais `orderOut` : la fenêtre reste posée, vide et transparente aux clics (voir `init`).
            self.panel.ignoresMouseEvents = true
            self.model.mounted = false
            DebugLog.write("tiroir: fermé")
        }
    }

    /// L'app au premier plan montre-t-elle une fenêtre qui couvre tout cet écran ? Lu une fois, au moment d'ouvrir.
    static func fullScreenAppActive(on screen: NSScreen) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return false }
        let size = screen.frame.size
        return windows.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                let b = w[kCGWindowBounds as String] as? [String: CGFloat]
            else { return false }
            return abs((b["Width"] ?? 0) - size.width) < 1 && abs((b["Height"] ?? 0) - size.height) < 1
        }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
