import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

/// Every bundled theme must load, or picking it silently shows the macOS colours instead.
struct BundledThemeTests {
    static let ids = [
        "catppuccin-latte", "catppuccin-mocha", "dracula", "github-dark", "github-light", "gruvbox-dark", "gruvbox-light", "nord",
        "rose-pine", "rose-pine-dawn", "solarized-dark", "solarized-light", "tokyo-night",
    ]
    private static let lightIDs: Set = ["catppuccin-latte", "github-light", "gruvbox-light", "rose-pine-dawn", "solarized-light"]
    private static let required = ["keyword", "string", "comment", "type", "function", "number", "property", "attribute"]

    private static func luminance(_ colour: RGB) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(colour.red) + 0.7152 * linear(colour.green) + 0.0722 * linear(colour.blue)
    }

    private static func contrast(_ first: RGB, _ second: RGB) -> Double {
        let (light, dark) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
        return (light + 0.05) / (dark + 0.05)
    }

    @Test func theLibraryHoldsExactlyTheThirteenBundledThemes() {
        #expect(ThemeLibrary.bundled.ids == Self.ids)
    }

    @Test(arguments: ids)
    func theThemeLoadsAndColoursEveryCommonKind(id: String) throws {
        let colours = try #require(ThemeLibrary.bundled.colours(of: id))
        for kind in Self.required {
            #expect(colours.syntax[kind] != nil, "\(id) colours no \(kind)")
        }
    }

    /// A wrong mode puts the theme in the wrong slot, and a role read from the wrong key puts dark text on a dark background.
    @Test(arguments: ids)
    func theModeMatchesTheBackgroundAndTheTextReadsOnIt(id: String) throws {
        let colours = try #require(ThemeLibrary.bundled.colours(of: id))
        #expect(colours.isDark == !Self.lightIDs.contains(id))
        #expect((Self.luminance(colours.background) < Self.luminance(colours.foreground)) == colours.isDark)
        #expect(Self.contrast(colours.foreground, colours.background) >= 3, "\(id)")
    }

    @Test(arguments: ids)
    func eachThemeShipsWithItsLicence(id: String) throws {
        let folder = try #require(ThemeLibrary.bundled.folder)
        let licence = try String(contentsOf: folder.appending(path: "\(id).LICENSE"), encoding: .utf8)
        #expect(licence.contains("Permission is hereby granted"), "\(id) has no MIT licence")
    }

    @Test func anUnknownIdAndTheMacOSThemesHaveNoColours() {
        #expect(ThemeLibrary.bundled.colours(of: "no-such-theme") == nil)
        #expect(ThemeLibrary.bundled.colours(of: TerminalThemes.macOSLight) == nil)
        #expect(ThemeLibrary.bundled.colours(of: "monokai-pro") == nil)
    }

    @Test func aBrokenThemeFileGivesNoColours() throws {
        let folder = URL(fileURLWithPath: "/tmp/kelpie-themes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(#"[{"id": "nord", "uiTheme": "vs-dark"}]"#.utf8).write(to: folder.appending(path: "index.json"))
        try Data("{\"colors\": ".utf8).write(to: folder.appending(path: "nord.json"))

        #expect(ThemeLibrary(folder: folder).colours(of: "nord") == nil)
    }
}

extension BundledThemeTests {
    /// A row that offers an id the library cannot read would show the macOS colours for it.
    @Test func theEditorRowsOfferExactlyTheBundledFilesAndTheMacOSPair() {
        let offered = ThemeCatalog.bundled.choices(for: .editor).map(\.value)
            .filter { ![EditorThemes.sameAsTerminal, TerminalThemes.macOSLight, TerminalThemes.macOSDark].contains($0) }
        #expect(offered.sorted() == ThemeLibrary.bundled.ids)
    }
}

extension BundledThemeTests {
    @Test("Catches: bundled constants coloured as variables, so true and null lose the theme's constant colour")
    func gruvboxSolarizedAndRosePineKeepTheirConstantColour() {
        #expect(ThemeLibrary.bundled.colours(of: "gruvbox-dark")?.syntax["constant"]?.hexString == "#d3869b")
        #expect(ThemeLibrary.bundled.colours(of: "solarized-dark")?.syntax["constant"]?.hexString == "#b58900")
        #expect(ThemeLibrary.bundled.colours(of: "rose-pine")?.syntax["constant"]?.hexString == "#ebbcba")
    }

    @Test("Catches: a missing index, a listed theme with no file or a path in the id crashes or poisons the other themes")
    func aLibraryWithoutAnIndexOrAFileStillServesTheRest() throws {
        let folder = URL(fileURLWithPath: "/tmp/kelpie-library-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(ThemeLibrary(folder: folder).ids.isEmpty)
        #expect(ThemeLibrary(folder: nil).colours(of: "dracula") == nil)

        try Data(#"[{"id": "ghost", "uiTheme": "vs"}, {"id": "real", "uiTheme": "vs-dark"}]"#.utf8).write(to: folder.appending(path: "index.json"))
        try Data(##"{"colors": {"editor.background": "#101010"}, "tokenColors": []}"##.utf8).write(to: folder.appending(path: "real.json"))
        let library = ThemeLibrary(folder: folder)
        #expect(library.colours(of: "ghost") == nil)
        #expect(library.colours(of: "real")?.background.hexString == "#101010")
        #expect(library.colours(of: "../index") == nil)
    }
}

extension BundledThemeTests {
    /// Catppuccin colours user constants peach and built-ins red, and tree-sitter's constant capture is mostly user constants.
    @Test func catppuccinMochaConstantsTakeTheUserConstantColour() {
        #expect(ThemeLibrary.bundled.colours(of: "catppuccin-mocha")?.syntax["constant"]?.hexString == "#fab387")
    }
}
