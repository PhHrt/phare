import LighthouseCore
import SwiftUI

/// Onglet « Lighthouse » des réglages : appairage avec Portal par un code, mode discret.
struct LighthouseSettings: View {
    let store: LighthouseStore
    @State private var code = ""
    @State private var busy = false
    @State private var message: String?
    @State private var failed = false

    var body: some View {
        Form {
            Section {
                LabeledContent("État") { Text(statusText).foregroundStyle(statusColor) }
                if store.isPaired {
                    Button("Oublier", role: .destructive) {
                        Task {
                            await store.forget()
                            message = nil
                        }
                    }
                } else {
                    TextField("Code d'appairage", text: $code, prompt: Text("8 caractères"))
                        .font(.system(.body, design: .monospaced))
                        .onSubmit(pair)
                    Button("Appairer", action: pair)
                        .disabled(busy || PairingCode.normalize(code) == nil)
                    if let message {
                        Text(message).font(.caption).foregroundStyle(failed ? .red : .secondary)
                    }
                }
            } header: {
                Text("Portal")
            } footer: {
                Text(
                    "Le code s'affiche dans l'admin de Portal (8 caractères, valable 5 minutes). Lighthouse l'échange contre un jeton, gardé dans un fichier que vous seul pouvez lire. Il ne parle qu'à Portal, sur ce Mac."
                )
            }
            Section {
                Toggle(
                    "Mode discret",
                    isOn: Binding(get: { store.discreet }, set: { store.discreet = $0 }))
            } footer: {
                Text("Masque dans le tiroir les titres des tâches tirées des mails (partage d'écran, présentation).")
            }
        }
        .formStyle(.grouped)
        .task { await store.syncPairing() }
    }

    private var statusText: String {
        switch store.feed.status {
        case .notPaired: String(localized: "Pas appairé")
        case .unauthorized: String(localized: "Jeton refusé : appairage à refaire")
        case .incompatible: String(localized: "Appairé, version de l'API non prise en charge")
        default: String(localized: "Appairé")
        }
    }

    private var statusColor: Color {
        switch store.feed.status {
        case .notPaired: .secondary
        case .unauthorized, .incompatible: .orange
        default: .green
        }
    }

    private func pair() {
        guard !busy, PairingCode.normalize(code) != nil else { return }
        busy = true
        Task {
            let outcome = await store.pair(code: code)
            busy = false
            failed = outcome != .paired
            switch outcome {
            case .paired:
                code = ""
                message = nil
            case .refused(let reason):
                message = reason ?? String(localized: "Code refusé : il est faux, expiré ou déjà utilisé.")
            case .unreachable:
                message = String(localized: "Portal ne répond pas. Vérifie qu'il tourne sur ce Mac.")
            case .failed:
                message = String(localized: "Réponse inattendue de Portal, ou jeton impossible à enregistrer.")
            }
        }
    }
}
