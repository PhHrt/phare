import AppKit
import IslandCore
import SwiftUI

/// Ouvre le tiroir quand le pointeur reste collé au bord de l'écran, le ferme quand il s'en va ou sur un clic
/// ailleurs. Il se branche sur les moniteurs de souris de l'île (aucun moniteur en plus) ; tant que le tiroir
/// est fermé et le pointeur loin du bord, rien ne se mesure ni ne tourne.
@MainActor
final class DrawerController {
    let model = DrawerModel()
    private let panel = DrawerPanel()
    private var dwell = EdgeDwell()
    private var dwellTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    /// Ouvert par commande de debug : ne se referme ni à la souris ni au clic.
    private var pinned = false
    private var screenFrame: NSRect = .zero
    private var drawerFrame: NSRect = .zero

    var windowNumber: Int { panel.windowNumber }
    /// Ouvert (ou en train de s'ouvrir) : vrai de `open` jusqu'à `close`.
    private var isOpen = false

    /// Les données de l'app (agenda, agents, mesures…) : le tiroir les lit, il n'a pas de provider à lui.
    private let islandModel: IslandModel

    init(sharing island: IslandPanelController, islandModel: IslandModel) {
        self.islandModel = islandModel
        // Même hôte que l'île (taille imposée par la fenêtre, premier clic accepté).
        let host = FirstMouseHostingView(rootView: DrawerRoot().environment(model).environment(islandModel))
        host.frame = panel.contentRect(forFrameRect: panel.frame)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        island.onPointerMoved = { [weak self] in self?.pointerMoved() }
        island.onMouseDown = { [weak self] in self?.mouseDown() }
    }

    // MARK: Souris

    private func pointerMoved() {
        guard Prefs.drawerEnabled else {
            if isOpen { close() }
            dwellTask?.cancel()
            dwell.reset()
            return
        }
        let p = NSEvent.mouseLocation
        if isOpen {
            guard !pinned else { return }
            let inside = DrawerGeometry.hitRect(frame: drawerFrame, screen: screenFrame, side: model.side).contains(p)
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
        evaluateDwell(at: p)
    }

    private func evaluateDwell(at p: CGPoint) {
        let side = Prefs.drawerSide
        // Écran sous le pointeur ; la marge d'un point rattrape le bord, que `contains` exclut.
        guard NSMenu.menuBarVisible(),
              let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(p) }) else {
            dwell.reset()
            dwellTask?.cancel()
            return
        }
        let event = dwell.feed(pointer: p, screen: screen.frame, side: side, now: ProcessInfo.processInfo.systemUptime)
        if event == .open {
            dwellTask?.cancel()
            open(on: screen, side: side)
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

    private func open(on screen: NSScreen, side: DrawerSide) {
        guard !isOpen else { return }
        isOpen = true
        // Les mesures (processeur, mémoire, réseau) tournent tant que le tiroir est ouvert.
        islandModel.drawerOpen = true
        hideTask?.cancel()
        closeTask?.cancel()
        closeTask = nil
        pinned = false
        screenFrame = screen.frame
        drawerFrame = DrawerGeometry.frame(visibleFrame: screen.visibleFrame, side: side)
        model.side = side
        let margin = DrawerMetrics.shadowMargin
        panel.setFrame(drawerFrame.insetBy(dx: -margin, dy: -margin), display: false)
        panel.orderFrontRegardless()
        DebugLog.write("tiroir: ouvert (\(side.rawValue))")
        model.shown = false
        // Une image à l'état « fermé » d'abord, pour que le glissement parte bien du bord.
        let animation: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.18)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOpen else { return }
            withAnimation(animation) { self.model.shown = true }
        }
    }

    func close() {
        closeTask?.cancel()
        closeTask = nil
        pinned = false
        dwell.reset()
        guard isOpen else { return }
        isOpen = false
        islandModel.drawerOpen = false
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .easeIn(duration: 0.2)) { model.shown = false }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, let self, !self.model.shown else { return }
            self.panel.orderOut(nil)
            DebugLog.write("tiroir: fermé")
        }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
