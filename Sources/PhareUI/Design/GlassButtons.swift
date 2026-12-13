import SwiftUI

/// Bouton principal de l'édition (Poser, Fait, OK) : verre teinté de la couleur d'action du thème, texte
/// lisible dessus, lueur facultative. Dessiné à la main comme `TintedGlassButtonStyle` (le tiroir ne prend
/// pas le focus : le style « prominent » du système perdrait sa teinte).
public struct PrimaryGlassButtonStyle: ButtonStyle {
    public var compact = false
    public init(compact: Bool = false) { self.compact = compact }

    public func makeBody(configuration: Configuration) -> some View {
        ThemedLabel(configuration: configuration, compact: compact)
    }

    private struct ThemedLabel: View {
        let configuration: Configuration
        let compact: Bool
        @Environment(\.phareTheme) private var theme

        var body: some View {
            configuration.label
                .font(.system(size: compact ? 11.5 : 13, weight: .semibold))
                .foregroundStyle(theme.onAccent)
                .padding(.horizontal, compact ? 10 : 14)
                .frame(minHeight: compact ? 24 : 28)
                .glassEffect(
                    .regular.tint(theme.accent.opacity(configuration.isPressed ? 0.6 : 0.78)).interactive(),
                    in: Capsule()
                )
                .shadow(color: (theme.glow ?? .clear).opacity(0.35), radius: theme.glow == nil ? 0 : 7)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
                .contentShape(Capsule())
        }
    }
}

/// Bouton neutre en verre : actions secondaires et externes.
public struct SecondaryGlassButtonStyle: ButtonStyle {
    public var compact = false
    public init(compact: Bool = false) { self.compact = compact }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, compact ? 10 : 14)
            .frame(minHeight: compact ? 24 : 28)
            .glassEffect(
                .regular.tint(.white.opacity(configuration.isPressed ? 0.16 : 0.08)).interactive(), in: Capsule()
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}
