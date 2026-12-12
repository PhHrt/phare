import CoreGraphics
import Foundation
import Testing

@testable import PhareCore

@Suite("Colonnes Étagère et Presse-papiers de l'île")
struct FilesColumnsTests {
    @Test func filesColumnHeights() {
        #expect(FilesColumnSizing.shelf(files: 0) == FilesColumnSizing.title)
        #expect(FilesColumnSizing.shelf(files: 5) == FilesColumnSizing.title + FilesColumnSizing.thumbnail)
        #expect(FilesColumnSizing.clipboard(items: 0) == FilesColumnSizing.title)
        #expect(
            FilesColumnSizing.clipboard(items: 9)
                == FilesColumnSizing.title + 3 * FilesColumnSizing.clipboardRow + 2 * FilesColumnSizing.clipboardSpacing
        )
        // Trois vignettes tiennent dans la plus étroite des colonnes.
        let row = 3 * FilesColumnSizing.thumbnail + 2 * FilesColumnSizing.thumbnailSpacing
        #expect(row <= GeneralLayout.Column(kind: .shelf, width: .narrow).points)
    }

    @Test func filesColumnsBelongToTheirFeature() {
        #expect(GeneralLayout.columns(for: .shelf) == [.shelf])
        #expect(GeneralLayout.columns(for: .clipboard) == [.clipboard])
        let layout = GeneralLayout.standard
        #expect(layout.hidden == [.shelf, .clipboard])
        var added = layout
        added.addColumns(for: .shelf)
        #expect(added.columns.last?.kind == .shelf)
        #expect(added.hidden == [.clipboard])
    }
}
