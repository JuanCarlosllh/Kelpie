import Foundation
import KelpieCore
import Testing

struct StatusPaletteTests {
    /// PRMaster's measured extremes of a glass background, each ending past the worst one seen on screen.
    private static let lightGlass: [RGB] = [.hex(0xFFFFFF), .hex(0xECECEC), .hex(0xB9BDC1)]
    private static let darkGlass: [RGB] = [.hex(0x1E1E1E), .hex(0x2B2B2B), .hex(0x5D5D5D)]

    /// WCAG 1.4.11 asks 3:1 of graphics, and the glyph is the only mark of the status on the row.
    @Test(arguments: [false, true], [false, true])
    func everyTintClearsTheGraphicsFloorOnTheSidebarGlass(isDark: Bool, increasedContrast: Bool) {
        for tint in StatusTint.allCases {
            let ink = StatusPalette.foreground(tint, isDark: isDark, increasedContrast: increasedContrast)
            for background in isDark ? Self.darkGlass : Self.lightGlass {
                #expect(contrast(ink, background) >= 3, "\(tint) on \(background)")
            }
        }
    }

    @Test(arguments: [false, true])
    func increasedContrastNeverLosesContrast(isDark: Bool) {
        let background = isDark ? Self.darkGlass.last! : Self.lightGlass.last!
        for tint in StatusTint.allCases {
            let standard = StatusPalette.foreground(tint, isDark: isDark, increasedContrast: false)
            let increased = StatusPalette.foreground(tint, isDark: isDark, increasedContrast: true)
            #expect(contrast(increased, background) > contrast(standard, background), "\(tint)")
        }
    }

    /// WCAG 1.4.3 asks 4.5:1 of small text. White on system orange reads at about 2:1.
    @Test(arguments: [false, true], [false, true])
    func theAttentionBadgeNumberReadsAsText(isDark: Bool, increasedContrast: Bool) {
        let badge = StatusPalette.attentionBadge(isDark: isDark, increasedContrast: increasedContrast)
        #expect(contrast(badge.ink, badge.fill) >= 4.5)
    }

    @Test(arguments: [false, true])
    func increasedContrastSharpensTheAttentionBadge(isDark: Bool) {
        let standard = StatusPalette.attentionBadge(isDark: isDark, increasedContrast: false)
        let increased = StatusPalette.attentionBadge(isDark: isDark, increasedContrast: true)
        #expect(contrast(increased.ink, increased.fill) > contrast(standard.ink, standard.fill))
    }

    /// A prominent orange button draws its title in white, which system orange fails at about 2:1.
    @Test func theAttentionButtonFillReadsUnderWhiteText() {
        #expect(contrast(.hex(0xFFFFFF), StatusPalette.attentionButton) >= 4.5)
    }

    /// The orange of a "needs you" label sits on the window, not on glass, and is text.
    @Test(arguments: [false, true], [false, true])
    func orangeTextReadsOnTheWindow(isDark: Bool, increasedContrast: Bool) {
        let ink = StatusPalette.foreground(.orange, isDark: isDark, increasedContrast: increasedContrast)
        #expect(contrast(ink, isDark ? .hex(0x1E1E1E) : .hex(0xFFFFFF)) >= 4.5)
    }

    private func contrast(_ first: RGB, _ second: RGB) -> Double {
        let (lighter, darker) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func luminance(_ color: RGB) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}
