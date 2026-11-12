import KelpieCore
import Testing

/// The dashboard has always sat below the terminals, so an unset value must keep it there.
struct WorkerPlacementTests {
    @Test func anUnsetPlacementIsTheBottom() {
        #expect(WorkerPlacement() == .bottom)
    }

    @Test func aStoredPlacementWinsAndAnUnknownOneIsRefused() throws {
        #expect(try WorkerPlacement(values: SettingValues().setting("orchestrator.worker-placement", to: "left")) == .left)
        #expect(try WorkerPlacement(values: SettingValues().setting("orchestrator.worker-placement", to: "right")) == .right)
        #expect(throws: CommandError.self) { try SettingValues().setting("orchestrator.worker-placement", to: "top") }
    }

    /// The dashboard's menu and the Settings window offer the same placements under the same names.
    @Test func theSettingOffersEveryPlacementByItsMenuTitle() throws {
        let setting = try #require(BuiltInSettings.descriptor("orchestrator.worker-placement"))

        #expect(setting.kind == .choice(WorkerPlacement.allCases.map { SettingChoice($0.rawValue, $0.title) }))
        #expect(WorkerPlacement.allCases.map(\.title) == ["Bottom", "Left", "Right"])
        #expect(setting.section == .orchestrator)
    }
}
