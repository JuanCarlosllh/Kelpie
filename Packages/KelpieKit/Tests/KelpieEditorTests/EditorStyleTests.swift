import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// File tabs and reviews take every font, metric and colour from the style, so a wrong value changes every open file.
@MainActor
struct EditorStyleTests {
    private func style(_ change: (inout EditorSettings) -> Void = { _ in }) -> EditorStyle {
        var settings = EditorSettings()
        change(&settings)
        return EditorStyle(settings: settings)
    }

    /// A TextKit 1 stack without padding, so glyph positions are plain multiples of the advance. The layout manager holds its storage weakly.
    private func measured<Result>(_ text: String, in style: EditorStyle, _ read: (NSLayoutManager) -> Result) -> Result {
        let storage = NSTextStorage(string: text, attributes: style.attributes)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 1000, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        return withExtendedLifetime(storage) { read(layout) }
    }

    private func resolved(_ color: NSColor, in appearance: NSAppearance.Name) throws -> NSColor {
        var result: NSColor?
        try #require(NSAppearance(named: appearance)).performAsCurrentDrawingAppearance {
            result = color.usingColorSpace(.sRGB)
        }
        return try #require(result)
    }

    private func hex(_ color: NSColor) -> String {
        String(
            format: "#%02x%02x%02x",
            Int((color.redComponent * 255).rounded()),
            Int((color.greenComponent * 255).rounded()),
            Int((color.blueComponent * 255).rounded()),
        )
    }

    @Test func noValuesGiveTheSystemMonospacedFontAt13Points() {
        let font = style().font

        #expect(font == NSFont.monospacedSystemFont(ofSize: 13, weight: .regular))
        #expect(style().gutterFont.pointSize == 11)
    }

    @Test func aFamilyThatIsNotInstalledFallsBackToTheSystemMonospacedFontAtTheSize() {
        let font = style { $0.fontFamily = "No Such Mono"; $0.fontSize = 20 }.font

        #expect(font.familyName == NSFont.monospacedSystemFont(ofSize: 20, weight: .regular).familyName)
        #expect(font.pointSize == 20)
    }

    @Test func anInstalledFamilyIsUsed() throws {
        let family = try #require(NSFontManager.shared.availableFontFamilies.first { $0 == "Menlo" })

        #expect(style { $0.fontFamily = family }.font.familyName == family)
    }

    @Test func aTabReachesTheNextStopAtTheTabWidthInColumns() {
        let style = style { $0.tabWidth = 4 }
        let start = measured("\tx\n", in: style) { $0.location(forGlyphAt: 1).x }

        #expect(abs(start - 4 * style.advance) < 0.5)
    }

    @Test func aLineHeightOfOneHundredPercentKeepsTheFontsOwnLine() {
        let style = style()
        let (height, natural) = measured("x\n", in: style) { (
            $0.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height,
            $0.defaultLineHeight(for: style.font),
        ) }

        #expect(height == natural)
    }

    /// Extra height above the text alone would leave every line hanging off the line below.
    @Test func aLineHeightOfOneHundredFiftyPercentCentresTheText() {
        let line = { (layout: NSLayoutManager) in (
            height: layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height,
            baseline: layout.location(forGlyphAt: 0).y,
        ) }
        let plain = measured("x\n", in: style(), line)
        let tall = measured("x\n", in: style { $0.lineHeight = 1.5 }, line)

        #expect(abs(tall.height - 1.5 * plain.height) <= 1)
        #expect(abs(tall.baseline - (tall.height - plain.height) / 2 - plain.baseline) <= 1)
    }

    /// TextKit takes a shorter line's cut from above the text, where fonts keep room for accents, and the space below stays.
    @Test func aLineHeightOfEightyPercentKeepsTheSpaceBelowTheText() {
        let line = { (layout: NSLayoutManager) in
            (height: layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height, baseline: layout.location(forGlyphAt: 0).y)
        }
        let plain = measured("x\n", in: style(), line)
        let short = measured("x\n", in: style { $0.lineHeight = 0.8 }, line)

        #expect(abs(short.height - 0.8 * plain.height) <= 1)
        #expect(abs((short.height - short.baseline) - (plain.height - plain.baseline)) <= 0.5)
        #expect(style { $0.lineHeight = 0.8 }.lift == 0)
    }

    /// Core Text drops the setting for a font without contextual alternates, and Kohinoor Devanagari ships with macOS and has them.
    @Test func ligaturesOffTurnOffContextualAlternates() throws {
        let off = style { $0.fontFamily = "Kohinoor Devanagari"; $0.usesLigatures = false }
        #expect(off.font.familyName == "Kohinoor Devanagari")
        #expect(CTFontCopyFeatureSettings(style { $0.fontFamily = "Kohinoor Devanagari" }.font as CTFont) == nil)
        let features = try #require(CTFontCopyFeatureSettings(off.font as CTFont) as? [[String: Any]])

        #expect(features.contains {
            $0[kCTFontFeatureTypeIdentifierKey as String] as? Int == kContextualAlternatesType
                && $0[kCTFontFeatureSelectorIdentifierKey as String] as? Int == kContextualAlternatesOffSelector
        })
        #expect(off.attributes[.ligature] as? Int == 0)
        #expect(style().attributes[.ligature] as? Int == 1)
    }

    /// One colour serves both modes, so a switch of the macOS appearance repaints without telling the views.
    @Test func eachColourTakesTheLightThemeInLightModeAndTheDarkThemeInDarkMode() throws {
        let colours = style { $0.lightTheme = "catppuccin-latte"; $0.darkTheme = "catppuccin-mocha" }.colours

        #expect(try hex(resolved(colours.background, in: .aqua)) == "#eff1f5")
        #expect(try hex(resolved(colours.background, in: .darkAqua)) == "#1e1e2e")
        #expect(try hex(resolved(colours.color(for: .keyword), in: .darkAqua)) == "#cba6f7")
        #expect(try hex(resolved(colours.color(for: .constant), in: .darkAqua)) == "#fab387")
    }

    @Test func theMacOSThemeInItsOwnModeIsTheSystemColour() throws {
        let colours = style().colours

        #expect(try hex(resolved(colours.background, in: .darkAqua)) == hex(resolved(.textBackgroundColor, in: .darkAqua)))
        #expect(try hex(resolved(colours.color(for: .keyword), in: .aqua)) == hex(resolved(.systemPink, in: .aqua)))
    }

    @Test func macOSLightInTheDarkSlotKeepsItsLightColours() throws {
        let colours = style { $0.darkTheme = TerminalThemes.macOSLight }.colours

        #expect(try hex(resolved(colours.background, in: .darkAqua)) == hex(resolved(.textBackgroundColor, in: .aqua)))
        #expect(try hex(resolved(colours.color(for: .keyword), in: .darkAqua)) == hex(resolved(.systemPink, in: .aqua)))
    }

    @Test func anUnknownThemeGivesTheMacOSThemeOfTheMode() throws {
        let colours = style { $0.darkTheme = "no-such-theme" }.colours

        #expect(try hex(resolved(colours.background, in: .darkAqua)) == hex(resolved(.textBackgroundColor, in: .darkAqua)))
    }

    @Test func aWashMixesTheRoleOfEachModeWithItsOwnAlpha() throws {
        let colours = style { $0.lightTheme = "catppuccin-latte"; $0.darkTheme = "catppuccin-mocha" }.colours

        let dark = try resolved(colours.wash(\.added, alpha: 0.15), in: .darkAqua)
        #expect(hex(dark) == "#a6e3a1")
        #expect(abs(dark.alphaComponent - 0.15) < 0.01)
    }
}
