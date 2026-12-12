import PhareCore
import SwiftUI

/// Musique en colonne : pochette et titre, barre de lecture, commandes au centre.
struct MusicColumn: View {
    let nowPlaying: NowPlaying

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ArtworkView(image: nowPlaying.artwork, size: 44, corner: 10)
                    .shadow(color: nowPlaying.accent.opacity(0.35), radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(nowPlaying.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(nowPlaying.artist).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Scrubber(nowPlaying: nowPlaying)
            Controls(isPlaying: nowPlaying.isPlaying)
                .frame(maxWidth: .infinity)
        }
    }
}

struct NothingPlaying: View {
    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(image: nil, size: 44, corner: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text("Rien en lecture").font(.system(size: 13.5, weight: .semibold))
                Text("Lance un morceau ou une vidéo").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}
