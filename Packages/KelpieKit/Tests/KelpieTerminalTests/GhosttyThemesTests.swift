import Foundation
import KelpieCore
@testable import KelpieTerminal
import Testing

struct GhosttyThemesTests {
    private static func values(light: String? = nil, dark: String? = nil) throws -> SettingValues {
        var values = SettingValues()
        if let light { values = try values.setting("terminal.theme-light", to: light) }
        if let dark { values = try values.setting("terminal.theme-dark", to: dark) }
        return values
    }

    private static func config(_ values: SettingValues) throws -> GhosttyConfig {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kelpie-\(UUID().uuidString).ghostty")
        try TerminalOptions.file(for: values).write(to: url, atomically: true, encoding: .utf8)
        return try GhosttyConfig(user: .none, settings: url, kelpie: #require(GhosttyConfig.bundled))
    }

    @Test func bothRowsBecomeOnePairInTheGhosttyFile() throws {
        let lines = try GhosttyThemes.lines(for: Self.values(light: "nord-light", dark: "dracula"))

        #expect(lines == ["theme = light:Nord Light,dark:Dracula"])
    }

    @Test func anUnsetRowUsesTheMacOSThemeOfItsMode() throws {
        #expect(try GhosttyThemes.lines(for: Self.values(dark: "dracula")) == ["theme = light:Apple System Colors Light,dark:Dracula"])
        #expect(try GhosttyThemes.lines(for: Self.values(light: "nord-light")) == ["theme = light:Nord Light,dark:Apple System Colors"])
    }

    @Test func withNoThemeTheGhosttyConfigKeepsItsOwn() {
        #expect(GhosttyThemes.lines(for: SettingValues()).isEmpty)
        #expect(GhosttyThemes.lines(for: SettingValues(stored: ["terminal.theme-dark": .string("gone")])).isEmpty)
    }

    @Test func minimalKiwiIsWrittenAsItsPathInsideKelpie() throws {
        let line = try #require(GhosttyThemes.lines(for: Self.values(dark: "minimal-kiwi")).first)

        #expect(line.hasSuffix("/themes/minimal-kiwi"))
    }

    @Test(arguments: ["/tmp/a,b/themes", "/tmp/a:b/themes", "/tmp/a=b/themes"])
    func aPathGhosttyWouldSplitFallsBackToTheMacOSTheme(themes: String) throws {
        let lines = try GhosttyThemes.lines(for: Self.values(dark: "minimal-kiwi"), themes: URL(fileURLWithPath: themes))

        #expect(lines == ["theme = light:Apple System Colors Light,dark:Apple System Colors"])
    }

    @Test func everyCuratedThemeHasASource() {
        #expect(TerminalThemes.choices.filter { GhosttyThemes.sources[$0.value] == nil }.map(\.value) == [])
    }

    /// Only the light slot is opened on a bare config, so a missing theme shows up as a diagnostic.
    @Test(arguments: TerminalThemes.choices.map(\.value))
    func everyCuratedThemeLoadsWithoutComplaint(id: String) throws {
        #expect(try Self.config(Self.values(light: id, dark: id)).diagnostics == [])
    }

    @Test func minimalKiwiKeepsTheColoursOfTheWarpTheme() throws {
        let config = try Self.config(Self.values(light: "minimal-kiwi", dark: "minimal-kiwi"))

        #expect(config.color("background") == "#191a1b")
        #expect(config.color("foreground") == "#c5c8c6")
    }

    /// Ghostty reports no C value for `cursor-color`, so the theme file itself is read.
    @Test func minimalKiwiTakesTheWarpAccentAsItsCursor() throws {
        let line = try #require(GhosttyThemes.lines(for: Self.values(dark: "minimal-kiwi")).first)
        let path = try String(#require(line.split(separator: ",dark:").last))

        #expect(try String(contentsOfFile: path, encoding: .utf8).contains("cursor-color = #82cd64\n"))
    }
}

extension GhosttyThemesTests {
    @Test("Catches: an id without a Ghostty source in one slot drops or replaces the other slot")
    func aRemovedIDInOneSlotKeepsTheOther() {
        let both = SettingValues(stored: ["terminal.theme-light": .string("gone-import"), "terminal.theme-dark": .string("terminal")])
        #expect(GhosttyThemes.lines(for: both).isEmpty)
        let one = SettingValues(stored: ["terminal.theme-light": .string("gone-import"), "terminal.theme-dark": .string("dracula")])
        #expect(GhosttyThemes.lines(for: one) == ["theme = light:Apple System Colors Light,dark:Dracula"])
    }
}
