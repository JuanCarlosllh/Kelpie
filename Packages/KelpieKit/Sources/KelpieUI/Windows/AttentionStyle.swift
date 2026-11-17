import KelpieCore
import SwiftUI

/// Orange text dark enough to read on the window, from the measured `StatusPalette`.
struct AttentionInk: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        StatusTint.orange.color(isDark: environment.colorScheme == .dark, increasedContrast: environment.colorSchemeContrast == .increased)
    }
}

extension ShapeStyle where Self == AttentionInk {
    static var attention: AttentionInk {
        AttentionInk()
    }
}

extension View {
    /// A count that waits on the user: a filled orange capsule with a dark number, outlined under Increase Contrast.
    func attentionBadge() -> some View {
        modifier(AttentionBadge())
    }
}

private struct AttentionBadge: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let badge = StatusPalette.attentionBadge(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
        let ink = Color(.sRGB, red: badge.ink.red, green: badge.ink.green, blue: badge.ink.blue)
        content
            .foregroundStyle(ink)
            .background(Color(.sRGB, red: badge.fill.red, green: badge.fill.green, blue: badge.fill.blue), in: .capsule)
            .overlay {
                if contrast == .increased { Capsule().strokeBorder(ink, lineWidth: 1) }
            }
    }
}
