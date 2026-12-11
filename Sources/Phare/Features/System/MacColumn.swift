import PhareCore
import SwiftUI

/// Processeur, mémoire, réseau et quota Claude, une mesure par ligne.
struct MacColumn: View {
    @Environment(IslandModel.self) private var model
    let column: GeneralLayout.Column

    var body: some View {
        // Petites jauges rondes l'une sous l'autre, chacune avec sa légende à côté : la colonne reste étroite
        // et occupe la hauteur de la page. Le réseau dit sa qualité en un mot.
        VStack(alignment: .leading, spacing: 4) {
            if Prefs.systemStats {
                let s = model.systemStats
                if column.shows(.cpu) {
                    ring(String(localized: "CPU"), String(localized: "Processeur"), s?.cpu, SystemStatsRow.tint(s?.cpu ?? 0))
                }
                if column.shows(.memory) {
                    ring(String(localized: "RAM"), String(localized: "Mémoire"), s?.memory, SystemStatsRow.tint(s?.pressure ?? .normal))
                }
            }
            if column.shows(.quota), let usage = model.claudeUsage, let w = usage.fiveHour {
                ring("5 h", String(localized: "Quota Claude sur 5 heures"), w.percent / 100, ClaudeUsageRow.tint(w.percent))
            }
            if Prefs.systemStats, column.shows(.network) {
                network(model.systemStats?.network)
            }
        }
        .monospacedDigit()
    }

    private func item<Top: View>(_ caption: String, @ViewBuilder top: () -> Top) -> some View {
        HStack(spacing: 6) {
            top().frame(width: 22, height: 22)
            Text(caption)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func ring(_ caption: String, _ help: String, _ value: Double?, _ tint: Color) -> some View {
        item(caption) {
            ZStack {
                Circle().stroke(.primary.opacity(0.12), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: min(1, max(0, value ?? 0)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value.map { "\(Int(($0 * 100).rounded()))" } ?? "–")
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
            }
            // Sans animation : la valeur change chaque seconde, et 0,4 s d'animation à chaque fois faisait redessiner
            // l'île presque en continu sur un écran à 120 Hz (≈ 11 points de processeur mesurés).
        }
        .help(value.map { String(localized: "\(help) : \(Int(($0 * 100).rounded())) %") } ?? help)
    }

    private func network(_ quality: NetworkQuality?) -> some View {
        let q = quality ?? .good
        return item(q.label) {
            ZStack {
                Circle().fill(.primary.opacity(0.08))
                switch q {
                case .wired: Image(systemName: "cable.connector").font(.system(size: 10, weight: .semibold))
                case .offline: Image(systemName: "wifi.slash").font(.system(size: 10, weight: .semibold)).foregroundStyle(.red)
                default:
                    Image(systemName: "wifi", variableValue: Double(q.bars) / 3)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(q == .poor ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                }
            }
        }
        .help(String(localized: "Réseau : \(q.label)"))
    }

}
