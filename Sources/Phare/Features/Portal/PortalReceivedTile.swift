import PhareCore
import SwiftUI

/// Dernier fichier reçu de l'iPhone : aperçu, nom, glisser pour le déplacer, bouton Finder.
struct PortalReceivedTile: View {
    let item: PortalItem

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let t = item.thumbnail {
                    Image(nsImage: t).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: PortalService.symbol(for: item)).font(.system(size: 20))
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                if let url = item.url {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Text("Finder").foregroundStyle(.primary)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.mini)
                }
            }
        }
        .frame(height: 80, alignment: .center)
        .onDrag {
            if let url = item.url { return NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            return NSItemProvider()
        }
        .help("Reçu via Portal · glisser pour déplacer")
    }
}
