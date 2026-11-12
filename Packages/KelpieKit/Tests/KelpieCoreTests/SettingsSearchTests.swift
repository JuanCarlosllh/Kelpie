import KelpieCore
import Testing

struct SettingsSearchTests {
    private func found(_ query: String) -> [[SettingKey]]? {
        SettingsSearch.matches(query, in: BuiltInSettings.all)?.map { $0.settings.map(\.key) }
    }

    @Test func aWordFindsEverySettingWithAWordStartingWithItInCatalogOrder() {
        #expect(found("font") == [
            ["terminal.font-family", "terminal.font-size", "terminal.font-thicken"],
            ["editor.font-family", "editor.font-size", "editor.ligatures"],
        ])
        #expect(found("FONT") == found("font"))
    }

    @Test func everyWordMustMatchSoTwoShortWordsNarrowToOneSetting() {
        #expect(found("cur bl") == [["terminal.cursor-blink"]])
    }

    @Test func keywordsFindASettingWhoseTitleUsesOtherWords() {
        #expect(found("typeface") == [["terminal.font-family"], ["editor.font-family"]])
    }

    @Test(arguments: ["theme", "colour", "scheme"])
    func colourWordsFindBothThemeRowsOfTheTerminalAndTheEditor(query: String) {
        #expect(found(query) == [["terminal.theme-light", "terminal.theme-dark"], ["editor.theme-light", "editor.theme-dark"]])
    }

    @Test func editorWordsFindTheirRows() {
        #expect(found("ligatures") == [["editor.ligatures"]])
        #expect(found("ruler") == [["editor.page-guide"]])
        #expect(found("whitespace") == [["editor.invisibles", "editor.trim-whitespace"], ["diff.ignore-whitespace"]])
        #expect(found("context") == [["diff.context-lines"]])
    }

    @Test(arguments: ["side by side", "split", "unified"])
    func layoutWordsFindTheDiffLayout(query: String) {
        #expect(found(query) == [["diff.layout"]])
    }

    @Test(arguments: ["sidebar", "dashboard", "position"])
    func placementWordsFindTheWorkerList(query: String) {
        #expect(found(query) == [["orchestrator.worker-placement"]])
    }

    @Test func theFullKeyFromTheSocketFindsItsSetting() {
        #expect(found("terminal.font-size") == [["terminal.font-size"]])
    }

    @Test(arguments: SettingSection.allCases.filter { section in BuiltInSettings.all.contains { $0.section == section } })
    func theSectionTitleFindsTheWholeSectionWithItsCount(section: SettingSection) throws {
        let sections = try #require(SettingsSearch.matches(section.title, in: BuiltInSettings.all))

        #expect(sections.map(\.section) == [section])
        #expect(sections.first?.settings.count == BuiltInSettings.all.count { $0.section == section })
    }

    @Test func noMatchShowsNoSectionsButABlankQueryMeansBrowsing() {
        #expect(found("zzz") == [])
        #expect(found("") == nil)
        #expect(found("   ") == nil)
    }
}
