import CoreGraphics
import Foundation
import Testing

@testable import PhareCore

@Suite("Hauteurs des cartes Étagère et Presse-papiers")
struct DrawerCardSizingTests {
    @Test func shelfAndClipboardCardHeights() {
        let chrome = DrawerSizing.cardChrome
        #expect(DrawerSizing.shelfCard(files: 0) == chrome + DrawerSizing.emptyRow)
        #expect(DrawerSizing.shelfCard(files: 1) == chrome + DrawerSizing.shelfThumbnailRow)
        #expect(DrawerSizing.shelfCard(files: 9) == DrawerSizing.shelfCard(files: 3))
        #expect(DrawerSizing.clipboardCard(items: 0) == chrome + DrawerSizing.emptyRow)
        #expect(DrawerSizing.clipboardCard(items: 1) == chrome + DrawerSizing.clipboardRow)
        #expect(
            DrawerSizing.clipboardCard(items: 3)
                == chrome + 3 * DrawerSizing.clipboardRow + 2 * DrawerSizing.clipboardSpacing)
        // Au-delà de trois copies, la carte ne grandit plus.
        #expect(DrawerSizing.clipboardCard(items: 20) == DrawerSizing.clipboardCard(items: 3))
    }
}
