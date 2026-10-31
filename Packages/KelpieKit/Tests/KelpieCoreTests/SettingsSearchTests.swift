import KelpieCore
import Testing

struct SettingsSearchTests {
    private func found(_ query: String) -> [[SettingKey]]? {
        SettingsSearch.matches(query, in: BuiltInSettings.all)?.map { $0.settings.map(\.key) }
    }

    @Test func aWordFindsEverySettingWithAWordStartingWithItInCatalogOrder() {
        #expect(found("font") == [["terminal.font-family", "terminal.font-size", "terminal.font-thicken"]])
        #expect(found("FONT") == found("font"))
    }

    @Test func everyWordMustMatchSoTwoShortWordsNarrowToOneSetting() {
        #expect(found("cur bl") == [["terminal.cursor-blink"]])
    }

    @Test func keywordsFindASettingWhoseTitleUsesOtherWords() {
        #expect(found("typeface") == [["terminal.font-family"]])
    }

    @Test(arguments: ["theme", "colour", "scheme"])
    func colourWordsFindBothThemeRows(query: String) {
        #expect(found(query) == [["terminal.theme-light", "terminal.theme-dark"]])
    }

    @Test func theFullKeyFromTheSocketFindsItsSetting() {
        #expect(found("terminal.font-size") == [["terminal.font-size"]])
    }

    @Test func theSectionTitleFindsTheWholeSectionWithItsCount() throws {
        let sections = try #require(SettingsSearch.matches("terminal", in: BuiltInSettings.all))

        #expect(sections.map(\.section) == [.terminal])
        #expect(sections.first?.settings.count == BuiltInSettings.all.count)
    }

    @Test func noMatchShowsNoSectionsButABlankQueryMeansBrowsing() {
        #expect(found("zzz") == [])
        #expect(found("") == nil)
        #expect(found("   ") == nil)
    }
}
