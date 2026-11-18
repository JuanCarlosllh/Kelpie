import KelpieCore
import SwiftUI

/// Orange text dark enough to read on the window, from the measured `StatusPalette`.
struct AttentionInk: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        StatusTint.orange.color(isDark: environment.colorScheme == .dark, increasedContrast: environment.colorSchemeContrast == .increased)
    }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// The tint of a prominent orange button, under its white title.
    static let attentionButton = Color(StatusPalette.attentionButton)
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
        let ink = Color(badge.ink)
        content
            .foregroundStyle(ink)
            .background(Color(badge.fill), in: .capsule)
            .overlay {
                if contrast == .increased { Capsule().strokeBorder(ink, lineWidth: 1) }
            }
    }
}
