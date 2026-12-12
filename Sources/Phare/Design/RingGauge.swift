import SwiftUI

/// Anneau de jauge (processeur, mémoire) : un cercle de fond et un arc de 0 à `value`, depuis midi.
/// Sans animation : les mesures changent chaque seconde, et 0,4 s d'animation à chaque fois faisait redessiner
/// l'île et le tiroir presque en continu sur un écran à 120 Hz (≈ 11 points de processeur mesurés).
struct RingGauge: View {
    let value: Double
    let tint: Color
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, value)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
