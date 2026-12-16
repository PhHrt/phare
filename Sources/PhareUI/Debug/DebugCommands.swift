import AppKit
import PhareCore
import SwiftUI

extension AppDelegate {
    // Commandes de debug (`scripts/phare-debug.sh …`). N'importe quel programme du Mac peut poster une
    // notification distribuée : elles ne sont donc actives que si on l'a demandé explicitement avec
    // `defaults write io.github.phhrt.phare debugCommands -bool YES` (jamais dans une version distribuée).
    /// `<identifiant de l'app>.debug` : `io.github.phhrt.phare.debug` pour Phare, une autre pour chaque édition.
    static var debugNotificationName: Notification.Name {
        .init("\(Bundle.main.bundleIdentifier ?? "io.github.phhrt.phare").debug")
    }

    func startDebugCommands() {
        guard UserDefaults.standard.bool(forKey: "debugCommands") else { return }
        DistributedNotificationCenter.default().addObserver(
            forName: Self.debugNotificationName, object: nil,
            queue: .main
        ) { [weak self] note in
            let command = note.object as? String ?? ""  // lu hors du bloc isolé : Notification n'est pas Sendable
            MainActor.assumeIsolated {
                self?.handleDebugCommand(command)
            }
        }
    }

    func handleDebugCommand(_ command: String) {
        // `eq:<bundle id>:<préréglage>` active l'EQ d'une app, `eq-off:<bundle id>` le coupe.
        if command.hasPrefix("eq:") || command.hasPrefix("eq-off:") {
            let parts = command.split(separator: ":").map(String.init)
            guard parts.count >= 2 else { return }
            let app = parts[1]
            if parts[0] == "eq-off" {
                EQStore.shared.update(app) { $0.enabled = false }
            } else if let preset = Equalizer.presets.first(where: { $0.name == (parts.count > 2 ? parts[2] : "Basses") }
            ) {
                EQStore.shared.update(app) {
                    $0.enabled = true
                    $0.gains = preset.gains
                    $0.preset = preset.name
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                DebugLog.write("eq status \(app): \(EQStore.shared.engineStatus[app]?.label ?? "aucun")")
            }
            return
        }
        // `shelf-add:<chemin>` pose un fichier sur l'étagère, comme un glisser-déposer.
        if command.hasPrefix("shelf-add:") {
            self.model.addToShelf([URL(fileURLWithPath: String(command.dropFirst("shelf-add:".count)))])
            return
        }
        switch command {
        case "mic-toggle": self.model.toggleMicMute()
        case "inbox": self.model.beginTextEntry(.inbox)
        case _ where command.hasPrefix("flight-demo:"):
            // `flight-demo:<heures>` : vol fictif d'une heure dans N heures, avec la vraie météo.
            self.flightWeather?.demo(inHours: Double(command.dropFirst("flight-demo:".count)) ?? 12)
        case "flight-refresh":
            self.flightWeather?.refresh(force: true)
        case _ where command.hasPrefix("wheel-demo:"):
            self.convertWheel?.demo(URL(fileURLWithPath: String(command.dropFirst("wheel-demo:".count))), hovered: 1)
        case _ where command.hasPrefix("convert:"):
            // `convert:<format>:<chemin>` : conversion directe, pour tester le moteur sans la roue.
            let parts = command.split(separator: ":", maxSplits: 2).map(String.init)
            guard parts.count == 3, let target = Conversion.Target(rawValue: parts[1]) else { return }
            Task {
                do {
                    let made = try await Converter.convert(URL(fileURLWithPath: parts[2]), to: target)
                    DebugLog.write("convert -> \(made.map(\.lastPathComponent))")
                } catch {
                    DebugLog.write("convert échec : \(error.localizedDescription)")
                }
            }
        case "clipboard": self.model.beginTextEntry(.clipboard)
        case _ where command.hasPrefix("inbox-add:"):
            if let task = QuickTask.parse(String(command.dropFirst("inbox-add:".count))) {
                DebugLog.write("inbox-add -> \(self.model.addInboxTask(task))")
            }
        case "awake": self.model.keepAwakeManual ? self.model.stopKeepAwake() : self.model.setKeepAwake(nil)
        case _ where command.hasPrefix("phone-send:"):
            PortalService.shared.sendToPhone([URL(fileURLWithPath: String(command.dropFirst("phone-send:".count)))])
        case "phone-clipboard": PortalService.shared.sendClipboardToPhone()
        case _ where command.hasPrefix("shortcut:"):
            self.model.runShortcut(String(command.dropFirst("shortcut:".count)))
        case "prompter": self.model.prompterOn ? self.model.stopPrompter() : self.model.startPrompter()
        case "prompter-pause": self.model.togglePrompterPause()
        case _ where command.hasPrefix("layout-demo:"):
            let spec = String(command.dropFirst("layout-demo:".count))
            self.model.startLayoutDemo(spec)
            // Laisser l'île s'ouvrir et se dessiner avant de mesurer.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                DebugLog.write(self.model.layoutReport(spec: spec))
            }
        // `sweep` : un liseré d'action (balayage orange sur le contour), pour les captures.
        case "sweep": self.model.triggerActionSweep()
        case "layout-demo-end": self.model.endLayoutDemo()
        case "hold":
            // L'île reste ouverte pour une capture : `screencapture -l <fenêtre>` ne montre qu'elle.
            self.model.debugHold.toggle()
            if self.model.debugHold { self.model.isExpanded = true }
            DebugLog.write("hold=\(self.model.debugHold) fenêtre=\(self.panel?.windowNumber ?? 0)")
        // `drawer-open` / `drawer-close` / `drawer-page:<overview|agents|library|…>` : le tiroir, pour les captures.
        case "drawer-open":
            self.drawer?.open(debug: true)
            DebugLog.write("drawer fenêtre=\(self.drawer?.windowNumber ?? 0)")
        case "drawer-close": self.drawer?.close()
        // `drawer-snapshot:<dossier>` : chaque page du tiroir en PNG, sans capture d'écran (dossier vide : le cache).
        case _ where command.hasPrefix("drawer-snapshot:"):
            let folder = String(command.dropFirst("drawer-snapshot:".count))
            Task { await self.drawer?.snapshotPages(to: folder) }
        // `drawer-demo:1` remplit le tiroir de contenu fictif, `drawer-demo:0` rend l'état réel.
        case _ where command.hasPrefix("drawer-demo:"):
            self.model.setDrawerDemo(command.hasSuffix(":1"))
        case _ where command.hasPrefix("drawer-page:"):
            self.drawer?.model.page = DrawerPageID(rawValue: String(command.dropFirst("drawer-page:".count)))
        // `drawer-edit` : entre dans le mode édition de l'Aperçu ou en sort (captures).
        case "drawer-edit":
            if let drawer = self.drawer?.model {
                drawer.editingOverview ? drawer.finishEditing() : drawer.startEditing()
            }
        case "shelf-clear": self.model.clearShelf()
        case "onboarding": self.model.startOnboarding()
        case "edit-general": self.model.editingGeneral.toggle()
        case "check-updates": AppUpdater.shared.checkInBackground()
        // `settings` / `settings-close` : ouvre ou ferme la fenêtre des réglages (captures).
        case "settings":
            self.model.openSettingsWindow()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let w = NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.titled) }
                DebugLog.write("réglages fenêtre=\(w?.windowNumber ?? 0)")
            }
        case "settings-close":
            NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }.forEach { $0.close() }
        // `appearance:light|dark|system` : simule le thème de macOS pour Phare seul.
        case _ where command.hasPrefix("appearance:"):
            switch command.dropFirst("appearance:".count) {
            case "light": NSApp.appearance = NSAppearance(named: .aqua)
            case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
            default: NSApp.appearance = nil
            }
        // `onboarding-preview:<n>` : montre l'étape n sans rien appliquer ; `onboarding-cancel` ferme sans rien changer.
        case _ where command.hasPrefix("onboarding-preview:"):
            var state = self.model.onboarding ?? OnboardingState()
            state.index = Int(command.dropFirst("onboarding-preview:".count)) ?? 0
            self.model.onboarding = state
        case "onboarding-cancel":
            self.model.onboarding = nil
            self.model.isExpanded = false
        case "brightness-down": self.mediaKeys?.simulate(.brightnessDown)
        case "brightness-up": self.mediaKeys?.simulate(.brightnessUp)
        case "page-next": self.model.showPage(step: 1)
        case "page-prev": self.model.showPage(step: -1)
        case "toggle":
            self.model.isExpanded.toggle()
            DebugLog.write("debug toggle -> \(self.model.isExpanded) mode=\(self.model.mode)")
        case "toast": self.model.post(Toast(kind: .power(pluggedIn: true, percent: self.model.battery?.percent ?? 80)))
        case "login-on", "login-off":
            let error = LaunchAtLogin.set(command == "login-on")
            DebugLog.write("launch at login -> \(LaunchAtLogin.isEnabled) \(error ?? "")")
        case "portal-info":
            // Lien d'appairage et port, pour tester avec `portal-send` (journal local uniquement).
            DebugLog.write(
                "portal-info \(PortalService.shared.pairing?.url.absoluteString ?? "-") port=\(PortalService.shared.port ?? 0)"
            )
        case "lock-preview":
            // Aperçu de la carte d'écran verrouillé, sans verrouiller (5 s).
            self.lockScreen?.show(onLockScreen: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.lockScreen?.hidePreview() }
        case "headphones":
            // Rejoue l'annonce « écouteurs connectés » pour la sortie courante.
            if let d = self.model.audio.current {
                let b = AudioOutputProvider.battery(forDeviceNamed: d.name)
                DebugLog.write("headphones: \(d.name) transport=\(d.transport) battery=\(String(describing: b))")
                self.model.post(Toast(kind: .audioDevice(name: d.name, symbol: d.symbol, battery: b)))
            }
        default: break
        }
    }
}
