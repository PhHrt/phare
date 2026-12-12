import PhareCore
import SwiftUI

/// Volume ou luminosité : icône d'un côté de l'encoche, pourcentage de l'autre, barre de niveau dessous.
struct CompactLevelView: View {
    let hud: LevelHUD
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: hud.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Layout.compactWing)
                Spacer(minLength: notchWidth)
                Text(hud.label)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .frame(width: Layout.compactWing)
            }
            .frame(height: notchHeight)
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule().fill(hud.muted ? Color.white.opacity(0.35) : .white)
                            .frame(width: max(6, geo.size.width * hud.level))
                    }
            }
            .frame(height: 5)
            .padding(.horizontal, 18)
            .padding(.top, 3)
        }
        // Ressort sans rebond : un appui suivant reprend le mouvement en cours au lieu de repartir de zéro.
        .animation(.smooth(duration: 0.24), value: hud.level)
    }
}
