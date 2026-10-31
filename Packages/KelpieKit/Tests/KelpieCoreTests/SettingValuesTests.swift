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
}
