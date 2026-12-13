import AVKit
import AppKit
import PhareCore
import SwiftUI

/// Moitié gauche de la ligne d'état : date et météo.
struct StatusDateWeather: View {
    @Environment(IslandModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            // Date courte pour une île plus étroite ; la date complète en infobulle.
            Text(Date.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                .help(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
            if let w = model.weather {
                HStack(spacing: 4) {
                    Image(systemName: w.symbol)
                        // Les nuages « multicolores » sont blancs : illisibles sur le thème clair.
                        .symbolRenderingMode(colorScheme == .dark ? .multicolor : .hierarchical)
                    Text(String(localized: "\(Int(w.temperature.rounded()))°")).monospacedDigit()
                }
                .help(
                    "\(w.place) · \(w.label)" + (w.high.map { String(localized: " · max \(Int($0.rounded()))°") } ?? "")
                        + (w.low.map { String(localized: " · min \(Int($0.rounded()))°") } ?? ""))
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

/// Moitié droite de la ligne d'état : Concentration, boutons, sortie audio, batterie.
struct StatusControls: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            if model.isFocusActive {
                Image(systemName: "moon.fill").foregroundStyle(.indigo).help("Mode Concentration actif")
            }
            // La tasse reste visible tant que le Mac est gardé éveillé (c'est un témoin) ; sinon, elle est dans « … ».
            if Prefs.keepAwakeButton, model.keepAwakeLevel != .off {
                KeepAwakeButton()
            }
            MoreMenu()
            OutputMenu()
            AirPlayButton().frame(width: 18, height: 18).help("AirPlay")
            if let b = model.battery {
                HStack(spacing: 4) {
                    Image(systemName: b.isCharging ? "battery.100percent.bolt" : batteryIcon(b.percent))
                        .foregroundStyle(b.percent <= 20 && !b.pluggedIn ? .red : .secondary)
                    Text("\(b.percent) %").monospacedDigit()
                }
                .fixedSize()
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
    }

    private func batteryIcon(_ p: Int) -> String {
        switch p {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

/// Menu des sorties audio : la sortie courante est cochée, un clic change la sortie par défaut.
struct OutputMenu: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        Menu {
            ForEach(model.audio.devices) { device in
                Button {
                    model.selectOutput(device)
                } label: {
                    Label(device.name, systemImage: device.id == model.audio.currentID ? "checkmark" : device.symbol)
                }
            }
        } label: {
            Image(systemName: model.audio.current?.symbol ?? "speaker.wave.2.fill")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(model.audio.current.map { String(localized: "Sortie : \($0.name)") } ?? String(localized: "Sortie audio"))
    }
}

/// Bouton AirPlay système (liste les enceintes AirPlay / HomePod du réseau).
struct AirPlayButton: NSViewRepresentable {
    @Environment(IslandModel.self) private var model

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        model.airPlayButton = v
        v.isRoutePickerButtonBordered = false
        v.setRoutePickerButtonColor(.secondaryLabelColor, for: .normal)
        v.setRoutePickerButtonColor(.labelColor, for: .active)
        v.delegate = context.coordinator
        return v
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {}

    /// Dit à l'île qu'une popup AirPlay est ouverte : elle reste alors déployée.
    final class Coordinator: NSObject, AVRoutePickerViewDelegate {
        let model: IslandModel
        init(model: IslandModel) { self.model = model }

        func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {
            let model = model  // capturé sans `self` (le bloc isolé ne peut pas recevoir le Coordinator)
            MainActor.assumeIsolated { model.beginPopup() }
        }

        func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {
            let model = model  // capturé sans `self` (le bloc isolé ne peut pas recevoir le Coordinator)
            MainActor.assumeIsolated { model.endPopup() }
        }
    }
}

/// « … » : les actions moins fréquentes, rangées pour que la barre du haut (et donc l'île) reste étroite.
struct MoreMenu: View {
    @Environment(IslandModel.self) private var model

    private var isEmpty: Bool {
        !Prefs.prompter && !Prefs.quickAdd && !Prefs.clipboardHistory && !Prefs.keepAwakeButton
    }

    var body: some View {
        if !isEmpty {
            Menu {
                if Prefs.quickAdd {
                    Button("Ajouter une tâche dans l'Inbox", systemImage: "plus.circle") {
                        model.beginTextEntry(.inbox)
                    }
                    .keyboardShortcut("i", modifiers: [.command, .option])
                }
                // Un accès, pas un affichage : présent où que vive le presse-papiers (île ou tiroir), tant qu'il est activé.
                if Prefs.clipboardHistory {
                    Button("Historique du presse-papiers", systemImage: "doc.on.clipboard") {
                        model.beginTextEntry(.clipboard)
                    }
                    .keyboardShortcut("v", modifiers: [.command, .option])
                }
                if Prefs.prompter {
                    Button("Prompteur", systemImage: "text.aligncenter") { model.startPrompter() }
                }
                if Prefs.keepAwakeButton {
                    Menu("Garder le Mac éveillé", systemImage: "cup.and.saucer") {
                        Button("Jusqu'à ce que je l'arrête") { model.setKeepAwake(nil) }
                        ForEach(KeepAwake.durations.indices, id: \.self) { i in
                            let d = KeepAwake.durations[i]
                            Button(KeepAwake.durationLabel(d)) { model.setKeepAwake(d) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Plus d'actions")
        }
    }
}
