import AppKit
import KelpieCore
@testable import KelpieEditor
import KelpieThemes
import Testing

@MainActor
struct EditorThemeTests {
    private static func hex(_ color: NSColor, in appearance: NSAppearance.Name) -> String {
        var resolved = color
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return [resolved.redComponent, resolved.greenComponent, resolved.blueComponent]
            .reduce("#") { $0 + String(format: "%02x", Int(($1 * 255).rounded())) }
    }

    private static func theme(syntax: [String: RGB]) -> ThemeColours {
        let black = RGB.hex(0x000000)
        return ThemeColours(
            isDark: true, background: black, foreground: .hex(0xFFFFFF), selection: black, cursor: black, currentLine: black,
            lineNumber: black, guide: black, invisible: black, added: black, removed: black, modified: black, syntax: syntax, terminal: nil,
        )
    }

    @Test func mochaInDarkModeAndLatteInLightModeTakeTheirUpstreamBackgrounds() {
        let colours = EditorColours(light: "catppuccin-latte", dark: "catppuccin-mocha", themes: ThemeLibrary.bundled)

        #expect(Self.hex(colours.background, in: .darkAqua) == "#1e1e2e")
        #expect(Self.hex(colours.background, in: .aqua) == "#eff1f5")
    }

    @Test func anUnknownIdGivesTheMacOSColours() {
        let colours = EditorColours(light: "no-such-theme", dark: "monokai-pro", themes: ThemeLibrary.bundled)

        #expect(Self.hex(colours.background, in: .aqua) == Self.hex(.textBackgroundColor, in: .aqua))
        #expect(Self.hex(colours.foreground, in: .darkAqua) == Self.hex(.textColor, in: .darkAqua))
    }

    @Test func aKindAThemeLeavesOutTakesTheColourOfTheKindItGroupsWith() {
        let theme = Self.theme(syntax: ["function": .hex(0x0000FF), "number": .hex(0xFF0000), "keyword": .hex(0x00FF00)])

        #expect(theme.colour(for: .heading) == .hex(0x0000FF))
        #expect(theme.colour(for: .link) == .hex(0x0000FF))
        #expect(theme.colour(for: .constant) == .hex(0xFF0000))
        #expect(theme.colour(for: .tag) == .hex(0x00FF00))
        #expect(theme.colour(for: .variable) == theme.foreground)
    }
}
