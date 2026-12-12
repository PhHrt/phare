import AppKit
import PhareCore
import SwiftUI

extension IslandModel {
    var shelfVisible: Bool { Prefs.shelf && (!shelfItems.isEmpty || shelfTargeted) }
}
