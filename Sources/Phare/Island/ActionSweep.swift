import PhareCore
import SwiftUI

/// Contour de l'île rogné sur une fenêtre glissante : `head` (0…1) est la position de la tête du segment,
/// `span` sa longueur en fraction du contour. Le tracé de `NotchShape` part du coin haut gauche, descend le côté
/// gauche, longe la courbe du bas puis remonte à droite : 0 → 1 va donc bien de gauche à droite.
/// `head` est animable (une seule animation explicite pilote tout le balayage).
struct SweepOutline: Shape {
    var shape: NotchShape
    var head: CGFloat
    var span: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(shape.animatableData, head) }
        set {
            shape.animatableData = newValue.first
            head = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        // La tête va de 0 à 1 + span, pour que la queue sorte aussi complètement du contour.
        let to = min(1, head * (1 + span))
        let from = max(0, head * (1 + span) - span)
        guard to > from else { return Path() }
        return shape.path(in: rect).trimmedPath(from: from, to: to)
    }
}

/// Liseré orange qui court le long du contour de l'île pour accompagner une action attendue.
/// La vue n'existe que pendant le balayage (≈ 1,4 s) : au repos rien ne se dessine ni ne s'anime.
/// Mouvement réduit : pas de trajet, une brève pulsation douce de tout le contour.
struct ActionSweep: View {
    let shape: NotchShape
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mounted = false
    @State private var head: CGFloat = 0
    @State private var alpha: Double = 0
    @State private var task: Task<Void, Never>?

    private static let orange = Color(red: 1.0, green: 0.58, blue: 0.20)
    private static let window: CGFloat = 0.18

    var body: some View {
        ZStack {
            if mounted { sweep }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in play() }
        .onDisappear { task?.cancel() }
    }

    private var sweep: some View {
        // Mouvement réduit : tout le contour (fenêtre = 100 %), la tête reste au bout.
        let span: CGFloat = reduceMotion ? 1 : Self.window
        return ZStack {
            // Lueur douce : même tracé, plus large, flou.
            SweepOutline(shape: shape, head: head, span: span)
                .stroke(Self.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .blur(radius: 4)
                .opacity(0.45)
            // Queue qui s'efface : trois couches de plus en plus courtes, de plus en plus opaques.
            ForEach(0..<3, id: \.self) { i in
                SweepOutline(shape: shape, head: head, span: span * (1 - CGFloat(i) * 0.33))
                    .stroke(Self.orange, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .opacity(reduceMotion ? 0.5 : [0.3, 0.55, 1][i])
            }
        }
        .opacity(alpha)
    }

    private func play() {
        task?.cancel()
        mounted = true
        head = 0
        alpha = 0
        task = Task {
            // Une image à l'état initial d'abord, pour que l'animation parte bien de zéro.
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                head = 1
                withAnimation(.easeOut(duration: 0.25)) { alpha = 0.9 }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.25)) { alpha = 0 }
                try? await Task.sleep(for: .milliseconds(300))
            } else {
                withAnimation(.easeInOut(duration: 1.3)) { head = 1 }
                withAnimation(.easeOut(duration: 0.15)) { alpha = 1 }
                try? await Task.sleep(for: .milliseconds(1100))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.25)) { alpha = 0 }
                try? await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            mounted = false
        }
    }
}
