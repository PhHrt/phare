import AppKit
import PhareCore
import QuickLookThumbnailing
import SwiftUI

/// Bande de dépôt en haut de l'île pendant qu'un fichier la survole (île large) : même allure que la zone de l'étagère.
struct ShelfDropZone: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(.cyan)
            Text("Dépose pour ranger sur l'étagère").font(.system(size: 12.5, weight: .medium))
        }
        .frame(maxWidth: .infinity)
        .frame(height: Layout.dropZone)
        .background(.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .foregroundStyle(.cyan.opacity(0.9))
        )
        .transition(.opacity)
    }
}

extension IslandModel {
    /// Pose sur l'étagère les fichiers déposés (île ou tiroir). `afterAdd` part sur le thread principal, une fois
    /// le premier fichier ajouté. Faux si l'étagère est désactivée : le dépôt est refusé.
    func acceptShelfDrop(_ providers: [NSItemProvider], afterAdd: @escaping @MainActor () -> Void = {}) -> Bool {
        guard Prefs.shelf else { return false }
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { @Sendable url, _ in
                guard let url else { return }
                DispatchQueue.main.async {
                    self.addToShelf([url])
                    afterAdd()
                }
            }
        }
        return true
    }
}

/// Un fichier de l'étagère : clic pour l'ouvrir, glisser pour le copier ailleurs, menu pour le reste.
struct ShelfTile: View {
    @Environment(IslandModel.self) private var model
    let item: ShelfItem
    /// Taille de la vignette (36 dans l'ancienne île, plus grande dans l'île large).
    var size: CGFloat = 36
    /// Petite croix au survol pour retirer le fichier de l'étagère (tiroir).
    var showsRemove = false
    /// Le nom sous la vignette ; sans lui, la vignette seule (colonne étroite de l'île, le nom reste dans l'infobulle).
    var showsName = true
    @State private var thumbnail: NSImage?
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: item.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.16, style: .continuous))
            if showsName {
                Text(item.name)
                    .font(.system(size: size > 40 ? 10.5 : 9.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: showsName ? size + 26 : size)
        .overlay(alignment: .topTrailing) {
            if showsRemove, hovering {
                Button {
                    model.removeFromShelf(item)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("Retirer de l'étagère")
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { NSWorkspace.shared.open(item.url) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .contextMenu {
            Button("Ouvrir") { NSWorkspace.shared.open(item.url) }
            Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            if Prefs.portal {
                Button("Envoyer à l'iPhone (Portal)") { PortalService.shared.sendToPhone([item.url]) }
            }
            Divider()
            Button("Retirer de l'étagère") { model.removeFromShelf(item) }
        }
        .help(String(localized: "\(item.name) · clic pour ouvrir, glisser pour copier"))
        .task(id: item.path) { thumbnail = await Self.thumbnail(for: item.url) }
    }

    /// Aperçu Quick Look (image, PDF…) ; à défaut, l'icône du Finder reste affichée.
    static func thumbnail(for url: URL) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: 112, height: 112),
            scale: NSScreen.main?.backingScaleFactor ?? 2,
            representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }
}
