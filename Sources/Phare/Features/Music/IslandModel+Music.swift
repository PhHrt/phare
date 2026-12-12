import AppKit
import PhareCore
import SwiftUI

extension IslandModel {
    var nowPlaying: NowPlaying? {
        get {
            if let layoutDemo { return layoutDemo.nowPlaying }
            return realNowPlaying
        }
        set { realNowPlaying = newValue }
    }

    /// Paroles synchronisées disponibles pour le morceau en cours.
    var hasSyncedLyrics: Bool {
        Prefs.lyrics && Prefs.showMusic && nowPlaying != nil && lyrics?.isSynced == true
    }

    /// Ligne de paroles affichée sous l'encoche en mode compact.
    var showsCompactLyrics: Bool {
        toast == nil && Prefs.lyricsInCompact && hasSyncedLyrics && nowPlaying?.isPlaying == true
    }
}
