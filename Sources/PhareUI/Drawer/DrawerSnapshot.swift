import AppKit
import PhareCore
import SwiftUI

extension DrawerController {
    /// Commande de debug `drawer-snapshot:<dossier>` : dessine chaque page du tiroir en PNG, sans capture d'écran
    /// (la fenêtre du tiroir est exclue des captures, et on ne demande aucune autorisation d'enregistrement).
    /// Le contenu de la fenêtre est dessiné dans une image par AppKit (`cacheDisplay`) ; un `pages.txt` donne
    /// l'ordre, l'identifiant et la taille en points de chaque page.
    func snapshotPages(to folder: String) async {
        let bundle = Bundle.main.bundleIdentifier ?? "io.github.phhrt.phare"
        let dir =
            folder.isEmpty
            ? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appending(path: bundle).appending(path: "drawer-snapshots")
            : URL(fileURLWithPath: folder)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch {
            DebugLog.write("tiroir: capture impossible (\(error.localizedDescription))")
            return
        }
        usageMuted = true
        defer { usageMuted = false }
        let wasOpen = model.mounted
        let originalPage = model.page
        let originalSub = model.subpage
        if !wasOpen { open(debug: true) }
        // Laisser le tiroir s'ouvrir et finir de glisser.
        try? await Task.sleep(for: .milliseconds(1500))
        let pages = DrawerCards.pages(
            island: islandModel, now: Date(),
            availableHeight: max(0, model.fullFrame.height - DrawerView.chrome),
            libraryContent: model.libraryContentHeight)
        var report = ""
        for (i, page) in pages.enumerated() {
            model.page = page.sections[0]
            model.subpage = page.index
            try? await Task.sleep(for: .milliseconds(700))
            let id = page.sections[0].rawValue + (page.index > 0 ? "-\(page.index)" : "")
            let name = "\(i)-\(id)"
            let size = renderGlass(to: dir.appending(path: "\(name).png"))
            report += "\(i)\t\(id)\t\(Int(size.width))x\(Int(size.height))\n"
        }
        try? report.write(to: dir.appending(path: "pages.txt"), atomically: true, encoding: .utf8)
        model.page = originalPage
        model.subpage = originalSub
        if !wasOpen {
            try? await Task.sleep(for: .milliseconds(200))
            close()
        }
        DebugLog.write("tiroir: capture → \(dir.path) (\(pages.count) pages)")
    }

    /// Dessine la zone du verre de la fenêtre en PNG ; rend sa taille en points.
    private func renderGlass(to url: URL) -> CGSize {
        guard let host = panel.contentView else { return .zero }
        host.layoutSubtreeIfNeeded()
        let screenRect = model.glassFrame
        let inWindow = panel.convertFromScreen(screenRect)
        var rect = host.convert(inWindow, from: nil).intersection(host.bounds)
        if rect.isEmpty { rect = host.bounds }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: rect) else { return rect.size }
        host.cacheDisplay(in: rect, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: url) }
        return rect.size
    }
}
