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

/// An imported VS Code theme reaches Ghostty only as a file Kelpie writes from hex colours.
struct ImportedGhosttyThemesTests {
    private struct Imported: ThemeLoading {
        let colours: ThemeColours?

        func colours(of id: String) -> ThemeColours? {
            id == "rose-pine-moon" ? colours : nil
        }
    }

    private let folder = URL(fileURLWithPath: "/tmp/kelpie-ghostty-themes-\(UUID().uuidString)")

    private static func colours(terminal: Bool) -> ThemeColours {
        let base = RGB.hex(0x232136)
        let palette = (0 ..< 16).map { RGB.hex(UInt32($0) * 0x0F0F0F) }
        return ThemeColours(
            isDark: true, background: base, foreground: .hex(0xE0DEF4), selection: base, cursor: base, currentLine: base, lineNumber: base,
            guide: base, invisible: base, added: base, removed: base, modified: base, syntax: [:],
            terminal: terminal ? ThemeColours.Terminal(
                background: base,
                foreground: .hex(0xE0DEF4),
                cursor: .hex(0x56526E),
                selection: .hex(0x44415A),
                palette: palette,
            ) : nil,
        )
    }

    private static func values(light: String? = nil, dark: String? = nil) -> SettingValues {
        SettingValues(stored: [light.map { ("terminal.theme-light", SettingValue.string($0)) }, dark.map { ("terminal.theme-dark", .string($0)) }]
            .compactMap(\.self).reduce(into: [:]) { $0[SettingKey(rawValue: $1.0)] = $1.1 })
    }

    @Test func anImportedThemeBecomesAFileOfColourLinesAndTheThemeLinePointsAtIt() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let values = Self.values(dark: "rose-pine-moon")

        let paths = GhosttyThemes.writeImported(values, themes: Imported(colours: Self.colours(terminal: true)), into: folder)

        let path = try #require(paths["rose-pine-moon"])
        let lines = try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 20)
        #expect(lines
            .allSatisfy {
                $0.wholeMatch(of: /(background|foreground|cursor-color|selection-background) = #[0-9a-f]{6}|palette = ([0-9]|1[0-5])=#[0-9a-f]{6}/) != nil
            })
        #expect(GhosttyThemes.lines(for: values, imported: paths) == ["theme = light:Apple System Colors Light,dark:\(path)"])
    }

    @Test func anImportWithoutTerminalColoursLeavesItsSlotToTheMacOSTheme() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let values = Self.values(light: "nord", dark: "rose-pine-moon")

        let paths = GhosttyThemes.writeImported(values, themes: Imported(colours: Self.colours(terminal: false)), into: folder)

        #expect(paths.isEmpty)
        #expect(GhosttyThemes.lines(for: values, imported: paths) == ["theme = light:Nord,dark:Apple System Colors"])
        #expect(GhosttyThemes.lines(for: Self.values(dark: "rose-pine-moon"), imported: paths).isEmpty)
    }

    @Test func ghosttyLoadsTheWrittenThemeWithoutComplaint() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let values = Self.values(light: "rose-pine-moon", dark: "rose-pine-moon")
        let paths = GhosttyThemes.writeImported(values, themes: Imported(colours: Self.colours(terminal: true)), into: folder)
        let settings = folder.appending(path: "settings.ghostty")
        try TerminalOptions.file(for: values, imported: paths).write(to: settings, atomically: true, encoding: .utf8)

        let config = try GhosttyConfig(user: .none, settings: settings, kelpie: #require(GhosttyConfig.bundled))

        #expect(config.diagnostics == [])
        #expect(config.color("background") == "#232136")
        #expect(config.color("foreground") == "#e0def4")
    }
}

extension ImportedGhosttyThemesTests {
    private struct Anything: ThemeLoading {
        let colours: ThemeColours

        func colours(of _: String) -> ThemeColours? {
            colours
        }
    }

    @Test func aFolderWithASpaceInItsPathStillLoadsTheImportedTheme() throws {
        let parent = URL(fileURLWithPath: "/tmp/kelpie ghostty \(UUID().uuidString)/Application Support")
        defer { try? FileManager.default.removeItem(at: parent.deletingLastPathComponent()) }
        let values = Self.values(light: "rose-pine-moon", dark: "rose-pine-moon")
        let paths = GhosttyThemes.writeImported(
            values, themes: Imported(colours: Self.colours(terminal: true)), into: parent.appending(path: "debug-0-settings-themes"),
        )
        let settings = parent.appending(path: "settings.ghostty")
        try TerminalOptions.file(for: values, imported: paths).write(to: settings, atomically: true, encoding: .utf8)

        let config = try GhosttyConfig(user: .none, settings: settings, kelpie: #require(GhosttyConfig.bundled))

        #expect(config.diagnostics == [])
        #expect(config.color("background") == "#232136", "the theme file was not loaded from \(settings.path)")
    }

    @MainActor
    @Test func theTerminalsWriteTheThemeFileBesideTheSettingsAndLoadItOnApply() throws {
        let parent = URL(fileURLWithPath: "/tmp/kelpie ghostty \(UUID().uuidString)/Application Support")
        defer { try? FileManager.default.removeItem(at: parent.deletingLastPathComponent()) }
        let settings = parent.appending(path: "debug-0-settings.json")
        let values = Self.values(light: "rose-pine-moon", dark: "rose-pine-moon")
        let terminals = GhosttyTerminals(user: .none, settings: settings, values: SettingValues(), themes: Imported(colours: Self.colours(terminal: true)))
        defer { terminals.shutdown() }

        try terminals.apply(values)

        let file = try String(contentsOf: settings, encoding: .utf8)
        #expect(file.contains("theme = light:\(parent.path)/debug-0-settings-themes/rose-pine-moon,dark:"))
        #expect(terminals.runtime?.config.diagnostics == [])
        #expect(terminals.runtime?.config.color("background") == "#232136")
    }

    @Test(arguments: ["../evil", "../../evil", "a/b", "ROSE", "rose pine", "a\nb", "theme = x", "é", String(repeating: "x", count: 101)])
    func aStoredIdThatIsNoThemeIdWritesNoFile(id: String) {
        defer { try? FileManager.default.removeItem(at: folder) }
        let values = Self.values(light: id, dark: id)

        let paths = GhosttyThemes.writeImported(values, themes: Anything(colours: Self.colours(terminal: true)), into: folder)

        #expect(paths.isEmpty)
        #expect(((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: "/tmp/evil"))
        #expect(GhosttyThemes.lines(for: values, imported: paths).isEmpty)
    }

    /// An import may share a terminal-only id, as Minimal Kiwi's VS Code version does, and must not replace Kelpie's palette.
    @Test func anImportSharingAKelpieIdLeavesTheTerminalOnKelpiesTheme() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let values = Self.values(dark: "minimal-kiwi")

        let paths = GhosttyThemes.writeImported(values, themes: Anything(colours: Self.colours(terminal: true)), into: folder)

        #expect(paths.isEmpty)
        #expect(GhosttyThemes.lines(for: values, imported: paths).first?.hasSuffix("/themes/minimal-kiwi") == true)
    }

    @Test(arguments: ["/tmp/a,b/x", "/tmp/a:b/x", "/tmp/a=b/x"])
    func aThemePathGhosttyWouldSplitFallsBackToTheMacOSThemeInsteadOfBreakingTheLine(path: String) {
        let lines = GhosttyThemes.lines(for: Self.values(dark: "rose-pine-moon"), imported: ["rose-pine-moon": path])

        #expect(lines == ["theme = light:Apple System Colors Light,dark:Apple System Colors"])
    }
}


@Suite struct TerminalOnlyGhosttyAttackTests {
    private struct Imported: ThemeLoading {
        let palette: ThemeColours
        func colours(of id: String) -> ThemeColours? { palette }
    }

    private static let importedColours: ThemeColours = {
        let red = RGB.hex(0xFF0000)
        let terminal = ThemeColours.Terminal(
            background: red, foreground: red, cursor: red, selection: red, palette: Array(repeating: red, count: 16),
        )
        return ThemeColours(
            isDark: true, background: red, foreground: red, selection: red, cursor: red, currentLine: red, lineNumber: red, guide: red,
            invisible: red, added: red, removed: red, modified: red, syntax: [:], terminal: terminal,
        )
    }()

    private var terminalOnlyIDs: [String] {
        let editor = Set(ThemeCatalog.bundled.choices(for: .editor).map(\.value))
        return TerminalThemes.choices.map(\.value).filter { !editor.contains($0) }
    }

    @Test func everyTerminalOnlyIdKeepsABundledGhosttySource() {
        #expect(terminalOnlyIDs.count == 9)
        for id in terminalOnlyIDs {
            #expect(GhosttyThemes.sources[id] != nil, "Catches: an import of \(id) would write its own Ghostty file over Kelpie's palette")
        }
    }

    @Test func aTerminalOnImportedTerminalOnlyIdWritesNoGhosttyFile() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gh-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for id in terminalOnlyIDs {
            let entry = ThemeEntry(id: id, title: id, isDark: true, hasTerminal: true)
            let catalog = ThemeCatalog(imported: [entry])
            var values = SettingValues()
            values = try values.setting(SettingDescriptor.themeLight.key, to: id, themes: catalog)
            values = try values.setting(SettingDescriptor.themeDark.key, to: id, themes: catalog)
            let paths = GhosttyThemes.writeImported(values, themes: Imported(palette: Self.importedColours), into: folder)
            #expect(paths.isEmpty, "Catches: the imported VS Code palette replaces Kelpie's bundled Ghostty file for \(id)")
            #expect(!FileManager.default.fileExists(atPath: folder.appending(path: id).path))
            #expect(GhosttyThemes.lines(for: values, imported: paths).first?.contains("light:") == true)
        }
    }
}
