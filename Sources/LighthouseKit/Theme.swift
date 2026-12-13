import LighthouseCore
import PhareUI
import SwiftUI

/// La palette « Faisceau » : la lumière du phare sur la nuit, un seul accent chaud (spec § 3.8).
enum Faisceau {
    static let theme = PhareTheme(
        accent: Color(red: 1.0, green: 184 / 255, blue: 76 / 255),
        onAccent: Color(red: 0x1A / 255, green: 0x12 / 255, blue: 0x06 / 255),
        glow: Color(red: 1.0, green: 184 / 255, blue: 76 / 255),
        inProgress: Color(red: 1.0, green: 0xC9 / 255, blue: 0x70 / 255),
        late: Color(red: 1.0, green: 0x7A / 255, blue: 0x85 / 255))

    /// Tons doux et désaturés des listes (points façon Rappels) : études, projets, perso, aviation, golf, autre.
    static let listTones: [Color] = [
        Color(red: 0x8F / 255, green: 0xB8 / 255, blue: 0xFF / 255),
        Color(red: 0xC9 / 255, green: 0xA7 / 255, blue: 0xFF / 255),
        Color(red: 0x9E / 255, green: 0xD9 / 255, blue: 0xB4 / 255),
        Color(red: 0x9F / 255, green: 0xD8 / 255, blue: 0xE8 / 255),
        Color(red: 0xE3 / 255, green: 0xC9 / 255, blue: 0xA8 / 255),
        Color(red: 0xC8 / 255, green: 0xCD / 255, blue: 0xD6 / 255),
    ]

    static func listColor(_ name: String) -> Color {
        listTones[ListName.toneIndex(name, count: listTones.count)]
    }

    /// Un ton de texte, traduit dans les couleurs du thème de l'édition.
    static func color(_ tone: LHTone, theme: PhareTheme) -> Color {
        switch tone {
        case .normal: .white.opacity(0.92)
        case .faint: .white.opacity(0.38)
        case .soon: theme.inProgress
        case .late: theme.late
        }
    }
}
