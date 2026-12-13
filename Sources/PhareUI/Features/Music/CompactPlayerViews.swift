import PhareCore
import SwiftUI

/// Pochette d'un côté de l'encoche, égaliseur animé de l'autre.
struct CompactPlayerView: View {
    let nowPlaying: NowPlaying
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ArtworkView(image: nowPlaying.artwork, size: 22, corner: 6)
                .frame(width: Layout.compactWing, alignment: .center)
            Spacer(minLength: notchWidth)
            MusicBars(color: nowPlaying.accent, isPlaying: nowPlaying.isPlaying)
                .frame(width: 22, height: 14)
                .frame(width: Layout.compactWing, alignment: .center)
        }
    }
}

/// Ligne de paroles courante, sous l'encoche.
struct CompactLyricsLine: View {
    let lyrics: Lyrics
    let nowPlaying: NowPlaying

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.2, paused: !nowPlaying.isPlaying)) { ctx in
            let idx = lyrics.lineIndex(at: nowPlaying.elapsed(at: ctx.date))
            let text = idx.map { lyrics.lines[$0].text } ?? ""
            Text(text.isEmpty ? "♪" : text)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(nowPlaying.accent)
                .lineLimit(1)
                .truncationMode(.tail)
                .id(idx ?? -1)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity))
                )
                .animation(.easeOut(duration: 0.25), value: idx)
                .frame(maxWidth: .infinity)
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.primary.opacity(0.12)
                    Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Quatre barres qui ondulent pendant la lecture, à plat en pause.
/// Animées par Core Animation (dans le serveur d'affichage) : quasiment aucun CPU pour l'app,
/// contrairement à une animation SwiftUI recalculée à chaque image.
struct MusicBars: NSViewRepresentable {
    let color: Color
    let isPlaying: Bool

    func makeNSView(context: Context) -> BarsView { BarsView() }

    func updateNSView(_ view: BarsView, context: Context) {
        view.update(color: NSColor(color).cgColor, playing: isPlaying)
    }

    final class BarsView: NSView {
        private let bars: [CALayer] = (0..<4).map { _ in CALayer() }
        private let durations: [CFTimeInterval] = [0.42, 0.55, 0.37, 0.5]
        private let peaks: [CGFloat] = [1.0, 0.75, 0.9, 0.65]
        private var playing: Bool?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            bars.forEach { layer?.addSublayer($0) }
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            let w: CGFloat = 3, gap: CGFloat = 2.5
            let total = 4 * w + 3 * gap
            for (i, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: w, height: bounds.height)
                bar.position = CGPoint(x: (bounds.width - total) / 2 + CGFloat(i) * (w + gap) + w / 2, y: bounds.midY)
                bar.cornerRadius = w / 2
            }
        }

        func update(color: CGColor, playing: Bool) {
            bars.forEach { $0.backgroundColor = color }
            guard playing != self.playing else { return }
            self.playing = playing
            for (i, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                if playing {
                    let a = CABasicAnimation(keyPath: "transform.scale.y")
                    a.fromValue = 0.3
                    a.toValue = peaks[i]
                    a.duration = durations[i]
                    a.autoreverses = true
                    a.repeatCount = .infinity
                    a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    bar.add(a, forKey: "bounce")
                } else {
                    bar.transform = CATransform3DMakeScale(1, 0.25, 1)
                }
            }
        }
    }
}

/// Halo très doux autour de l'île, de la couleur dominante de la pochette (12 pt au plus hors de la forme).
/// Le halo est dessiné une seule fois (forme floutée, rasterisée par `drawingGroup`) ; seule son opacité
/// s'anime : il « respire » doucement (4 s) pendant la lecture et s'efface en 0,6 s. Sans lecture, la vue
/// disparaît de la hiérarchie : plus rien ne se dessine ni ne s'anime. Mouvement réduit : halo fixe.
struct AlbumGlow: View {
    let shape: NotchShape
    let color: Color?
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mounted = false
    @State private var lit = false
    /// Dernière couleur connue : le halo garde sa teinte le temps de s'effacer.
    @State private var tint: Color = .clear
    @State private var task: Task<Void, Never>?

    private static let fade = Animation.easeOut(duration: 0.6)

    var body: some View {
        ZStack {
            if mounted { halo }
        }
        .allowsHitTesting(false)
        .onChange(of: active, initial: true) { _, on in set(on) }
        .onChange(of: color) { _, new in if active, let new { tint = new } }
        .onDisappear { task?.cancel() }
    }

    private var halo: some View {
        // Contour épais flouté, posé derrière l'île : la moitié intérieure est cachée par l'île, il ne reste
        // qu'un halo doux qui déborde de ≈ 10 pt. Pas de masque ni de rasterisation : rien à décaler.
        shape.stroke(tint, lineWidth: 8)
            .blur(radius: 6)
            // Lueur fixe : une « respiration » en boucle faisait redessiner l'île à chaque image (≈ +15 % de
            // processeur mesurés). Seuls l'apparition et l'effacement sont animés.
            .opacity(lit ? 0.5 : 0)
    }

    private func set(_ on: Bool) {
        task?.cancel()
        if on {
            if let color { tint = color }
            mounted = true
            task = Task {
                // Une image à l'opacité 0 d'abord, pour que l'apparition soit bien un fondu.
                try? await Task.sleep(for: .milliseconds(30))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : Self.fade) { lit = true }
            }
        } else if mounted {
            withAnimation(Self.fade) { lit = false }
            task = Task {
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                mounted = false
            }
        }
    }
}
