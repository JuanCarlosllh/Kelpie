import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieTerminal
@testable import KelpieUI
import Testing

@MainActor
struct SettingsModelTests {
    private let folder: URL
    private let file: SettingsFile
    private let terminals: GhosttyTerminals

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        file = SettingsFile(url: folder.appendingPathComponent("Kelpie/settings.json"))
        terminals = GhosttyTerminals(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"], settings: file.ghosttyURL, values: file.load())
    }

    private func model(store: (any SettingsStoring)? = nil) -> SettingsModel {
        SettingsModel(values: file.load(), store: store ?? file, terminal: terminals)
    }

    @Test func aChangedValueIsThereAfterARelaunch() throws {
        try model().set("terminal.font-size", to: "16")

        #expect(model().values.effective("terminal.font-size") == .number(16))
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(16))
    }

    @Test func aRejectedValueChangesNothingAndTellsItsRowWhy() throws {
        let settings = model()
        try settings.set("terminal.font-size", to: "16")

        #expect(throws: CommandError.self) { try settings.set("terminal.font-size", to: "500") }

        #expect(settings.values.effective("terminal.font-size") == .number(16))
        #expect(file.load().effective("terminal.font-size") == .number(16))
        #expect(settings.failures["terminal.font-size"] == "terminal.font-size must be a number from 6 to 72 pt in steps of 0.5")
        try settings.set("terminal.font-size", to: "17")
        #expect(settings.failures["terminal.font-size"] == nil)
    }

    @Test func whenTheFileCannotBeWrittenTheTerminalsKeepTheirValue() throws {
        let blocker = folder.appendingPathComponent("file")
        try Data().write(to: blocker)
        let settings = model(store: SettingsFile(url: blocker.appendingPathComponent("settings.json")))

        #expect(throws: SettingsStoreError.saveFailed) { try settings.set("terminal.font-size", to: "16") }

        #expect(settings.values == SettingValues())
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(13))
        #expect(settings.failures["terminal.font-size"] == SettingsStoreError.saveFailed.description)
    }

    @Test func aResetDropsTheKeyAndTheRowShowsWhatGhosttyUses() throws {
        let settings = model()
        try settings.set("terminal.font-size", to: "16")

        try settings.reset("terminal.font-size")

        #expect(file.load().stored["terminal.font-size"] == nil)
        #expect(settings.shown("terminal.font-size") == .number(13))
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(13))
    }

    @Test func typingShowsResultsAndClearingReturnsToTheSection() {
        let settings = model()

        settings.query = "cur bl"
        #expect(settings.results?.map { $0.settings.map(\.key) } == [["terminal.cursor-blink"]])

        settings.query = ""
        #expect(settings.results == nil)
        #expect(settings.section == .terminal)
    }

    @Test func openingAtASettingClearsTheSearchAndSelectsItsSection() throws {
        let settings = model()
        settings.query = "font"

        try settings.open(at: "terminal.cursor-style")

        #expect(settings.query == "")
        #expect(settings.section == .terminal)
        #expect(throws: CommandError.invalidArguments("unknown setting terminal.nope")) { try settings.open(at: "terminal.nope") }
    }
}
