import KelpieCore
import Testing

/// Automatic leaves the bundle icon, which follows the macOS appearance, so an unset value must never pin a colour.
struct AppIconStyleTests {
    @Test func anUnsetIconIsAutomatic() {
        #expect(AppIconStyle() == .automatic)
    }

    @Test func aStoredColourWinsAndAnUnknownOneIsRefusedWithTheChoices() throws {
        #expect(try AppIconStyle(values: SettingValues().setting("general.app-icon", to: "ochre")) == .ochre)
        #expect {
            try SettingValues().setting("general.app-icon", to: "purple")
        } throws: { error in
            String(describing: error).contains("one of automatic, original, light, night")
        }
    }

    @Test func theSettingOffersAutomaticFirstThenEveryColourInTheGeneralSection() throws {
        let setting = try #require(BuiltInSettings.descriptor("general.app-icon"))

        #expect(setting.kind == .choice(AppIconStyle.allCases.map { SettingChoice($0.rawValue, $0.title) }))
        #expect(AppIconStyle.allCases.map(\.rawValue) == [
            "automatic", "original", "light", "night", "graphite", "sky", "indigo", "plum", "crimson", "sunset", "ochre", "mint",
        ])
        #expect(setting.section == .general)
        #expect(setting.fallback == .string("automatic"))
    }
}
