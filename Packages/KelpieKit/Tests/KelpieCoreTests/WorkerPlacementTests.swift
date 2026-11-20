import KelpieCore
import Testing

/// The worker list is a column on the left unless the user chose otherwise, so a chosen placement must stay.
struct WorkerPlacementTests {
    @Test func anUnsetPlacementIsTheLeftColumn() {
        #expect(WorkerPlacement() == .left)
    }

    /// The preview opens inside the worker column, and a strip at the bottom is too short for a terminal.
    @Test func aBottomChosenBeforeShowsTheLeftColumn() {
        let stored = SettingValues(stored: [SettingDescriptor.workerPlacement.key: .string("bottom")])

        #expect(WorkerPlacement(values: stored) == .left)
    }

    @Test func aStoredPlacementWinsAndAnUnknownOneIsRefused() throws {
        #expect(try WorkerPlacement(values: SettingValues().setting("orchestrator.worker-placement", to: "left")) == .left)
        #expect(try WorkerPlacement(values: SettingValues().setting("orchestrator.worker-placement", to: "right")) == .right)
        #expect(throws: CommandError.self) { try SettingValues().setting("orchestrator.worker-placement", to: "top") }
        #expect(throws: CommandError.self) { try SettingValues().setting("orchestrator.worker-placement", to: "bottom") }
    }

    /// The dashboard's menu and the Settings window offer the same placements under the same names.
    @Test func theSettingOffersEveryPlacementByItsMenuTitle() throws {
        let setting = try #require(BuiltInSettings.descriptor("orchestrator.worker-placement"))

        #expect(setting.kind == .choice(WorkerPlacement.allCases.map { SettingChoice($0.rawValue, $0.title) }))
        #expect(WorkerPlacement.allCases.map(\.title) == ["Left", "Right"])
        #expect(setting.section == .orchestrator)
    }
}
