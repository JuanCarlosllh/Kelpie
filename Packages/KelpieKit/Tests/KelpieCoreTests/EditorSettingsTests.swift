import KelpieCore
import Testing

/// File tabs and reviews read these values, so a wrong default changes how every file looks.
struct EditorSettingsTests {
    @Test func noValuesKeepTodaysLookWithTheMacOSThemes() {
        let settings = EditorSettings()

        #expect(settings.fontFamily == nil)
        #expect(settings.fontSize == 13)
        #expect(settings.lineHeight == 1)
        #expect(settings.usesLigatures)
        #expect(settings.lightTheme == TerminalThemes.macOSLight)
        #expect(settings.darkTheme == TerminalThemes.macOSDark)
        #expect(settings.wrapsLines)
        #expect(settings.showsLineNumbers)
        #expect(settings.highlightsLine)
        #expect(settings.invisibles == .none)
        #expect(settings.pageGuide == nil)
        #expect(settings.tabWidth == 4)
        #expect(!settings.insertsSpaces)
        #expect(!settings.trimsWhitespace)
        #expect(!settings.addsFinalNewline)
    }

    @Test func sameAsTerminalFollowsTheTerminalThemeOfEachMode() throws {
        let settings = try EditorSettings(values: SettingValues().setting("terminal.theme-dark", to: "dracula"))

        #expect(settings.darkTheme == "dracula")
        #expect(settings.lightTheme == TerminalThemes.macOSLight)
    }

    @Test(arguments: ["terminal-basic", "terminal-basic-dark"])
    func aTerminalThemeWithNoEditorPaletteGivesTheMacOSThemeOfTheMode(theme: String) throws {
        let values = try SettingValues().setting("terminal.theme-light", to: theme).setting("terminal.theme-dark", to: theme)

        let settings = EditorSettings(values: values)

        #expect(settings.lightTheme == TerminalThemes.macOSLight)
        #expect(settings.darkTheme == TerminalThemes.macOSDark)
    }

    @Test func anEditorThemeWinsOverTheTerminalTheme() throws {
        let values = try SettingValues()
            .setting("terminal.theme-dark", to: "dracula")
            .setting("editor.theme-dark", to: "nord")
            .setting("editor.theme-light", to: "terminal")

        let settings = EditorSettings(values: values)

        #expect(settings.darkTheme == "nord")
        #expect(settings.lightTheme == TerminalThemes.macOSLight)
    }

    @Test func storedValuesReachEveryField() throws {
        let values = try SettingValues()
            .setting("editor.font-family", to: "JetBrains Mono")
            .setting("editor.font-size", to: "15.5")
            .setting("editor.line-height", to: "150")
            .setting("editor.ligatures", to: "false")
            .setting("editor.wrap-lines", to: "false")
            .setting("editor.line-numbers", to: "false")
            .setting("editor.highlight-line", to: "false")
            .setting("editor.invisibles", to: "trailing")
            .setting("editor.page-guide", to: "100")
            .setting("editor.tab-width", to: "8")
            .setting("editor.insert-spaces", to: "true")
            .setting("editor.trim-whitespace", to: "true")
            .setting("editor.final-newline", to: "true")

        let settings = EditorSettings(values: values)

        #expect(settings.fontFamily == "JetBrains Mono")
        #expect(settings.fontSize == 15.5)
        #expect(settings.lineHeight == 1.5)
        #expect(!settings.usesLigatures)
        #expect(!settings.wrapsLines)
        #expect(!settings.showsLineNumbers)
        #expect(!settings.highlightsLine)
        #expect(settings.invisibles == .trailing)
        #expect(settings.pageGuide == 100)
        #expect(settings.tabWidth == 8)
        #expect(settings.insertsSpaces)
        #expect(settings.trimsWhitespace)
        #expect(settings.addsFinalNewline)
    }

    /// Terminal Basic has no editor palette, so offering it would show a theme that looks like another.
    @Test func theThemeChoicesStartWithSameAsTerminalAndLeaveOutTerminalBasic() {
        #expect(EditorThemes.choices.first == SettingChoice("terminal", "Same as Terminal"))
        #expect(EditorThemes.choices.dropFirst().map(\.value) == EditorThemes.ids)
        #expect(!EditorThemes.ids.contains("terminal-basic"))
        #expect(!EditorThemes.ids.contains("terminal-basic-dark"))
        #expect(EditorThemes.ids.count == TerminalThemes.choices.count - 2)
    }
}

/// Reviews pass these to git, so a wrong default hides changes or shows too little around them.
struct DiffOptionsTests {
    @Test func noValuesGiveGitsThreeLinesOfContextAndKeepWhitespace() {
        #expect(DiffOptions() == DiffOptions(contextLines: 3, ignoresWhitespace: false))
    }

    @Test func storedValuesWin() throws {
        let values = try SettingValues().setting("diff.context-lines", to: "10").setting("diff.ignore-whitespace", to: "true")

        #expect(DiffOptions(values: values) == DiffOptions(contextLines: 10, ignoresWhitespace: true))
    }
}
