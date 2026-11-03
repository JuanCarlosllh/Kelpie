import KelpieCore
import Testing

/// Every reader's column follows this setting, so an unset value must keep the width readers had before it existed.
struct MarkdownWidthTests {
    @Test func anUnsetWidthIsMedium() {
        #expect(MarkdownWidth() == .medium)
    }

    @Test func aStoredWidthWinsAndAnUnknownOneIsRefused() throws {
        #expect(try MarkdownWidth(values: SettingValues().setting("markdown.width", to: "full")) == .full)
        #expect(throws: CommandError.self) { try SettingValues().setting("markdown.width", to: "huge") }
    }

    /// The reader's menu and the Settings window offer the same widths under the same names.
    @Test func theSettingOffersEveryWidthByItsMenuTitle() throws {
        let setting = try #require(BuiltInSettings.descriptor("markdown.width"))

        #expect(setting.kind == .choice(MarkdownWidth.allCases.map { SettingChoice($0.rawValue, $0.title) }))
        #expect(MarkdownWidth.allCases.map(\.title) == ["Narrow", "Medium", "Wide", "Full Width"])
        #expect(setting.section == .markdown)
    }
}
