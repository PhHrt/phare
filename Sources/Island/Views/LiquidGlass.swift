import SwiftUI

/// Verre de l'île et du tiroir, en un seul endroit pour qu'ils restent identiques.
///
/// Verre fumé (choisi par Paul le 10 décembre 2026, après essais) : aucun flou, le fond reste net derrière une
/// teinte bleu nuit légère, et c'est la lumière qui fait le verre (reflet spéculaire, bords lumineux, épaisseur).
/// Le verre du système a été écarté : derrière une fenêtre flottante, le serveur de fenêtres de macOS floute
/// toujours fortement, même réglé au minimum ; le rendu restait un « flou grisé ».
struct LiquidGlassBackground<S: Shape>: View {
    let shape: S

    /// Bleu nuit du phare, à peine teinté.
    private var smoke: Color { Color(red: 0.03, green: 0.05, blue: 0.10) }

    var body: some View {
        ZStack {
            // Ombre qui suit le contour : un trait épais flouté, posé dessous. (`.shadow` sur un verre dessinait
            // une ombre rectangulaire qui dépassait des coins arrondis.)
            shape.stroke(.black.opacity(0.30), lineWidth: 18)
                .blur(radius: 14)
                .offset(y: 7)
            // Teinte fumée, un peu plus dense en haut, où se trouve le texte le plus fin.
            shape.fill(LinearGradient(colors: [smoke.opacity(0.54), smoke.opacity(0.42)],
                                      startPoint: .top, endPoint: .bottom))
            // Bords lumineux : la lumière s'accumule dans l'épaisseur du verre, sur tout le pourtour.
            shape.stroke(.white.opacity(0.18), lineWidth: 14)
                .blur(radius: 10)
                .clipShape(shape)
            // Épaisseur : un filet sombre juste à l'intérieur du reflet, comme la tranche d'une lentille.
            shape.stroke(.black.opacity(0.22), lineWidth: 3)
                .blur(radius: 1.5)
                .clipShape(shape)
            // Reflet spéculaire : la lumière accroche le bord en haut à gauche et en bas à droite.
            shape.stroke(LinearGradient(stops: [.init(color: .white.opacity(0.55), location: 0),
                                                .init(color: .white.opacity(0.08), location: 0.35),
                                                .init(color: .white.opacity(0.06), location: 0.65),
                                                .init(color: .white.opacity(0.32), location: 1)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}
