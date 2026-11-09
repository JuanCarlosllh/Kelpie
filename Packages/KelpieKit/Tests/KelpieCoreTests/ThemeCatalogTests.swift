import KelpieCore
import Testing

struct ThemeCatalogTests {
    private static let dropped = ["monokai-pro", "monokai-pro-light", "nord-light", "one-half-dark", "one-half-light", "tokyo-night-day", "minimal-kiwi"]
    private static let moon = ThemeEntry(id: "rose-pine-moon", title: "Rosé Pine Moon", isDark: true, hasTerminal: true)
    private static let ayu = ThemeEntry(id: "ayu-light", title: "Ayu Light", isDark: false, hasTerminal: false)

    private static func values(_ slot: ThemeSlot, _ catalog: ThemeCatalog = .bundled) -> [String] {
        catalog.choices(for: slot).map(\.value)
    }

    @Test func theTerminalRowsKeepEveryGhosttyThemeInTheirOrder() {
        #expect(Self.values(.terminal) == TerminalThemes.choices.map(\.value))
        #expect(Self.values(.terminal).count == 24)
    }

    /// Picking a theme without a VS Code file would show the macOS colours, so the editor rows must not offer it.
    @Test func theEditorRowsOfferSameAsTerminalTheMacOSPairAndTheThirteenVSCodeThemes() {
        let editor = Self.values(.editor)

        #expect(editor.first == EditorThemes.sameAsTerminal)
        #expect(editor.count == 16)
        #expect(editor.contains(TerminalThemes.macOSLight) && editor.contains(TerminalThemes.macOSDark))
        for id in Self.dropped + ["terminal-basic", "terminal-basic-dark"] {
            #expect(!editor.contains(id), "\(id) has no VS Code file")
            #expect(Self.values(.terminal).contains(id))
        }
    }

    @Test func anImportWithTerminalColoursJoinsBothRowsAndOneWithoutOnlyTheEditor() {
        let catalog = ThemeCatalog(imported: [Self.moon, Self.ayu])

        #expect(catalog.contains("rose-pine-moon", for: .terminal) && catalog.contains("rose-pine-moon", for: .editor))
        #expect(!catalog.contains("ayu-light", for: .terminal) && catalog.contains("ayu-light", for: .editor))
    }

    @Test func importsSortAmongTheOwnThemesByTitle() {
        let editor = Self.values(.editor, ThemeCatalog(imported: [Self.moon, Self.ayu]))

        #expect(editor.prefix(2) == [EditorThemes.sameAsTerminal, "ayu-light"])
        #expect(editor.firstIndex(of: "rose-pine") ?? 0 < editor.firstIndex(of: "rose-pine-moon") ?? 0)
        #expect(editor.firstIndex(of: "rose-pine-moon") ?? 0 < editor.firstIndex(of: "solarized-dark") ?? 0)
    }

    @Test(arguments: ["rose-pine-moon", "github-dark", "a", "base16-3024"])
    func anIdIsLowercaseLettersDigitsAndDashes(id: String) {
        #expect(ThemeCatalog.isThemeID(id))
    }

    @Test(arguments: ["", "Rose-Pine", "rose pine", "a/b", "../x", "a\"b", "a\nb", "a=b", "a,b", "a:b", "rosé", String(repeating: "a", count: 101)])
    func anythingElseIsNoId(text: String) {
        #expect(!ThemeCatalog.isThemeID(text))
    }

    /// The socket must refuse an id the rows do not offer, and the error must name what they do offer.
    @Test func settingAThemeOutsideTheCatalogFailsAndListsTheCatalog() throws {
        let catalog = ThemeCatalog(imported: [Self.moon])

        let set = try SettingValues().setting("editor.theme-dark", to: "rose-pine-moon", themes: catalog)
        #expect(set.effective("editor.theme-dark") == .string("rose-pine-moon"))
        do {
            _ = try SettingValues().setting("editor.theme-dark", to: "ayu-light", themes: catalog)
            Issue.record("ayu-light is not in the catalog")
        } catch let CommandError.invalidArguments(message) {
            #expect(message.hasPrefix("editor.theme-dark must be one of terminal, "))
            #expect(message.contains("rose-pine-moon"))
        }
    }

    /// A removed import stays in the file, so a reimport brings the choice back.
    @Test func aStoredIdOutsideTheCatalogStaysStored() {
        let values = SettingValues(stored: ["editor.theme-dark": .string("rose-pine-moon"), "terminal.theme-dark": .string("Rose Pine")])

        #expect(values.effective("editor.theme-dark") == .string("rose-pine-moon"))
        #expect(values.effective("terminal.theme-dark") == nil)
    }
}

extension ThemeCatalogTests {
    /// An id the rows would refuse would show in the picker and fail when chosen, and `terminal` would shadow Same as Terminal.
    @Test func anImportWithAnIdTheRowsWouldRefuseIsLeftOut() {
        let bad = ThemeEntry(id: "Bad Id", title: "Bad", isDark: true, hasTerminal: true)
        let shadow = ThemeEntry(id: EditorThemes.sameAsTerminal, title: "Terminal", isDark: true, hasTerminal: true)

        #expect(ThemeCatalog(imported: [bad, shadow, Self.moon]).imported == [Self.moon])
    }

    /// Minimal Kiwi's VS Code version colours the editor, and the terminal rows keep the one Kelpie entry of that id.
    @Test func anImportOfATerminalOnlyIdJoinsTheEditorRowsAndSameAsTerminalFollowsIt() {
        let kiwi = ThemeEntry(id: "minimal-kiwi", title: "Minimal Kiwi", isDark: true, hasTerminal: true)
        let catalog = ThemeCatalog(imported: [kiwi])

        #expect(catalog.contains("minimal-kiwi", for: .editor))
        #expect(Self.values(.terminal, catalog) == Self.values(.terminal))
        let stored = SettingValues(stored: ["terminal.theme-dark": .string("minimal-kiwi")])
        #expect(EditorSettings(values: stored, catalog: catalog).darkTheme == "minimal-kiwi")
        #expect(EditorSettings(values: stored).darkTheme == TerminalThemes.macOSDark)
    }
}
