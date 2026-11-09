import KelpieCore
import Testing

struct SettingValuesTests {
    private func rejects(_ message: String, _ parse: () throws -> Void) {
        #expect(throws: CommandError.invalidArguments(message)) { try parse() }
    }

    @Test func eachKindTakesTheTextTheSocketSends() throws {
        let values = try SettingValues()
            .setting("terminal.font-size", to: "13.5")
            .setting("terminal.cursor-style", to: "bar")
            .setting("terminal.font-thicken", to: "true")
            .setting("terminal.font-family", to: "JetBrains Mono")

        #expect(values.effective("terminal.font-size") == .number(13.5))
        #expect(values.effective("terminal.cursor-style") == .string("bar"))
        #expect(values.effective("terminal.font-thicken") == .bool(true))
        #expect(values.effective("terminal.font-family") == .string("JetBrains Mono"))
    }

    @Test(arguments: ["200", "5.5", "abc", "nan", "inf", "13.3", ""])
    func aFontSizeOutsideItsRangeOrStepNamesTheKeyAndTheRange(text: String) {
        rejects("terminal.font-size must be a number from 6 to 72 pt in steps of 0.5") {
            _ = try SettingValues().setting("terminal.font-size", to: text)
        }
    }

    @Test func aChoiceNamesTheValuesItTakes() {
        rejects("terminal.cursor-style must be one of block, bar, underline or block_hollow") {
            _ = try SettingValues().setting("terminal.cursor-style", to: "beam")
        }
    }

    @Test(arguments: ["terminal.theme-light", "terminal.theme-dark"])
    func bothThemeRowsTakeEveryCuratedTheme(key: String) throws {
        for choice in TerminalThemes.choices {
            #expect(try SettingValues().setting(SettingKey(rawValue: key), to: choice.value).effective(SettingKey(rawValue: key)) == .string(choice.value))
        }
    }

    @Test func anUnknownThemeNamesTheKeyAndTheThemesItTakes() {
        #expect(throws: CommandError.self) { try SettingValues().setting("terminal.theme-dark", to: "Minimal Kiwi") }
        do {
            _ = try SettingValues().setting("terminal.theme-dark", to: "solarized")
        } catch let CommandError.invalidArguments(message) {
            #expect(message.hasPrefix("terminal.theme-dark must be one of catppuccin-latte, "))
            #expect(message.contains("minimal-kiwi"))
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test(arguments: ["files.show-hidden", "files.show-ignored"])
    func theFileListTogglesTakeTrueOrFalse(key: String) throws {
        let key = SettingKey(rawValue: key)

        #expect(try SettingValues().setting(key, to: "false").effective(key) == .bool(false))
        rejects("\(key.rawValue) must be true or false") { _ = try SettingValues().setting(key, to: "yes") }
    }

    /// A step of 0.1 would refuse 1.1 through floating point, so the line height counts whole percent.
    /// Fonts with a tall natural line, such as Iosevka, need less than 100 %.
    @Test(arguments: ["50", "85", "100", "125", "200"])
    func theLineHeightTakesWholePercentInStepsOfFive(text: String) throws {
        #expect(try SettingValues().setting("editor.line-height", to: text).effective("editor.line-height") == .number(Double(text) ?? 0))
    }

    @Test(arguments: ["112", "250", "45", "1.25"])
    func aLineHeightOffItsStepsNamesTheRange(text: String) {
        rejects("editor.line-height must be a number from 50 to 200 % in steps of 5") {
            _ = try SettingValues().setting("editor.line-height", to: text)
        }
    }

    /// git apply refuses a patch without context, and the review text must stay one it takes.
    @Test func contextLinesStartAtOne() throws {
        #expect(try SettingValues().setting("diff.context-lines", to: "1").effective("diff.context-lines") == .number(1))
        rejects("diff.context-lines must be a number from 1 to 1000 lines in steps of 1") {
            _ = try SettingValues().setting("diff.context-lines", to: "0")
        }
    }

    @Test(arguments: ["editor.theme-light", "editor.theme-dark"])
    func bothEditorThemeRowsTakeSameAsTerminalAndEveryEditorTheme(key: String) throws {
        let key = SettingKey(rawValue: key)

        for choice in ThemeCatalog.bundled.choices(for: .editor) {
            #expect(try SettingValues().setting(key, to: choice.value).effective(key) == .string(choice.value))
        }
        #expect(throws: CommandError.self) { try SettingValues().setting(key, to: "terminal-basic") }
        #expect(throws: CommandError.self) { try SettingValues().setting(key, to: "minimal-kiwi") }
    }

    @Test(arguments: BuiltInSettings.all.filter { $0.section != .terminal })
    func everySettingOutsideTheTerminalRefusesAWrongValueAndAcceptsItsDefault(setting: SettingDescriptor) {
        let wrong = switch setting.kind {
        case .toggle: "yes"
        case let .number(range, _, _): SettingValue.number(range.upperBound + 1).text
        case .choice, .theme: "no-such-value"
        case .text, .fontFamily: ""
        case .host: "not a host"
        case .secret: "x"
        }

        #expect(throws: CommandError.self) { try SettingValues().setting(setting.key, to: wrong) }
        #expect(setting.fallback.map(setting.kind.accepts) ?? true, "\(setting.key.rawValue)")
    }

    /// The settings window starts a group at each row whose group differs from the row above, so a row out of place splits its group.
    @Test func theEditorRowsComeInFiveGroupsInOrder() {
        let groups = BuiltInSettings.all.filter { $0.section == .editor }.map(\.group)

        #expect(groups.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } } == ["Font", "Colors", "Display", "Indentation", "Saving"])
    }

    @Test(arguments: ["yes", "1", "TRUE"])
    func aToggleTakesOnlyTrueOrFalse(text: String) {
        rejects("terminal.font-thicken must be true or false") {
            _ = try SettingValues().setting("terminal.font-thicken", to: text)
        }
    }

    @Test(arguments: ["Mono\nfont-family = Evil", "Mono\"", "Mono\u{1B}", ""])
    func aFontNameCannotInjectGhosttyLines(text: String) {
        rejects("terminal.font-family must be a name without quotes or control characters") {
            _ = try SettingValues().setting("terminal.font-family", to: text)
        }
    }

    @Test func anUnknownKeyIsRejectedSoATypoOverTheSocketIsNotSilentlyKept() {
        rejects("unknown setting terminal.font-sise") { _ = try SettingValues().setting("terminal.font-sise", to: "13") }
        rejects("unknown setting terminal.font-sise") { _ = try SettingValues().resetting("terminal.font-sise") }
    }

    @Test func valuesFromANewerBuildSurviveSoAnOlderBuildNeverErasesThem() throws {
        let loaded = SettingValues(stored: ["terminal.ligatures": .bool(true), "terminal.font-size": .number(500)])

        let changed = try loaded.setting("terminal.cursor-style", to: "bar").resetting("terminal.cursor-style")

        #expect(changed.stored == loaded.stored)
        #expect(changed.effective("terminal.ligatures") == nil)
        #expect(changed.effective("terminal.font-size") == nil)
    }

    @Test func resettingAnUnsetSettingChangesNothing() throws {
        let values = try SettingValues().setting("terminal.font-size", to: "14")

        #expect(try values.resetting("terminal.cursor-style") == values)
        #expect(try values.resetting("terminal.font-size") == SettingValues())
    }

    @Test func everyKeyIsUniqueAndStartsWithItsSection() {
        let keys = BuiltInSettings.all.map(\.key)

        #expect(Set(keys).count == keys.count)
        for setting in BuiltInSettings.all {
            #expect(setting.key.rawValue.hasPrefix(setting.section.rawValue + "."), "\(setting.key.rawValue)")
        }
    }

    // Catches: a token typed into the file stays stored, or the filter drops settings of a newer build and known ones with it
    @Test func aSecretInTheFileIsDroppedAndEveryOtherKeyStays() throws {
        let values = SettingValues(stored: [
            "jira.token": .string("hand-typed"),
            "terminal.ligatures": .bool(true),
            "terminal.font-size": .number(14),
            "jira.site": .string("acme.atlassian.net"),
        ])

        #expect(values.stored == [
            "terminal.ligatures": .bool(true),
            "terminal.font-size": .number(14),
            "jira.site": .string("acme.atlassian.net"),
        ])
        #expect(try values.setting("terminal.cursor-style", to: "bar").stored["jira.token"] == nil)
    }
}

extension SettingValuesTests {
    @Test("Catches: the terminal row accepts Same as Terminal")
    func sameAsTerminalBelongsToTheEditorRowsOnly() throws {
        #expect(throws: CommandError.self) { try SettingValues().setting("terminal.theme-light", to: "terminal") }
        #expect(try SettingValues().setting("editor.theme-light", to: "terminal").effective("editor.theme-light") == .string("terminal"))
    }

    @Test("Catches: the editor row's error lists ids the row refuses")
    func theEditorRowErrorListsOnlyEditorThemes() {
        let error = #expect(throws: CommandError.self) { try SettingValues().setting("editor.theme-dark", to: "monokai-pro") }
        guard case let .invalidArguments(reason)? = error else {
            Issue.record("expected invalidArguments, got \(String(describing: error))")
            return
        }
        #expect(reason.contains("catppuccin-mocha"))
        #expect(!reason.contains("monokai-pro"))
        #expect(!reason.contains("terminal-basic"))
    }

    @Test("Catches: ids with case, spaces, newlines or path pieces get through the catalog check", arguments: [
        "Dracula", " dracula", "dracula ", "dracula\n", "dracula/../x", "dr\"acula", "", "\u{0}",
    ])
    func idsOutsideTheShapeAreRefused(text: String) {
        #expect(throws: CommandError.self) { try SettingValues().setting("terminal.theme-dark", to: text) }
    }
}
