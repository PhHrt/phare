import PhareCore
import SwiftUI

struct ToastView: View {
    let toast: Toast
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: toast.id)
                .frame(width: Layout.compactWing)
            Spacer(minLength: notchWidth)
            Text(label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(tint)
                .frame(width: Layout.compactWing)
        }
    }

    private var icon: String {
        switch toast.kind {
        case .power(let plugged, _): plugged ? "bolt.fill" : "powerplug.portrait"
        case .lowBattery: "battery.25percent"
        case .audioDevice(_, let symbol, _): symbol
        case .portal(_, let symbol): symbol
        case .agent(.done): "checkmark.circle.fill"
        case .agent(.attention): "hand.raised.fill"
        case .meeting: "calendar"
        case .claudeUsage: "gauge.with.dots.needle.67percent"
        case .portalOutgoing: "iphone.and.arrow.forward"
        case .portalDelivered: "iphone"
        case .taskAdded: "checklist"
        case .taskFailed: "exclamationmark.triangle.fill"
        case .copied: "doc.on.clipboard.fill"
        case .converting: "arrow.triangle.2.circlepath"
        case .converted: "checkmark.circle.fill"
        case .convertFailed: "exclamationmark.triangle.fill"
        case .updateAvailable: "arrow.down.circle.fill"
        }
    }

    private var tint: Color {
        switch toast.kind {
        case .power(let plugged, _): plugged ? .green : .white
        case .lowBattery(let p): p <= 10 ? .red : .yellow
        case .audioDevice(_, _, let b): (b?.buds ?? 100) <= 20 ? .yellow : .white
        case .portal: .cyan
        case .agent(.done): .green
        case .agent(.attention): .orange
        case .meeting: .cyan
        case .claudeUsage(let p): p >= 95 ? .red : .orange
        case .portalOutgoing: .cyan
        case .portalDelivered: .green
        case .taskAdded: .orange
        case .taskFailed: .red
        case .copied: .cyan
        case .converting: .white
        case .converted: .green
        case .convertFailed: .red
        case .updateAvailable: .blue
        }
    }

    private var label: String {
        switch toast.kind {
        case .power(_, let p), .lowBattery(let p): "\(p) %"
        case .audioDevice(_, _, let b): b?.buds.map { "\($0) %" } ?? String(localized: "Connecté")
        case .portal: String(localized: "Reçu")
        case .agent(.done): String(localized: "Terminé")
        case .agent(.attention): String(localized: "Décision")
        case .meeting(let m): String(localized: "\(m) min")
        case .claudeUsage(let p): "\(p) %"
        case .portalOutgoing(let n): n > 1 ? String(localized: "\(n) en att.") : String(localized: "En attente")
        case .portalDelivered: String(localized: "Reçu")
        case .taskAdded: String(localized: "Ajoutée")
        case .taskFailed: String(localized: "Échec")
        case .copied: "Copié"
        case .converting: "…"
        case .converted(let n): n > 1 ? String(localized: "\(n) faits") : String(localized: "Converti")
        case .convertFailed: String(localized: "Échec")
        case .updateAvailable(let v): String(localized: "Phare \(v)")
        }
    }
}
