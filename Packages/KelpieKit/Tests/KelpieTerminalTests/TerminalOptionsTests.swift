import Foundation
import KelpieCore
@testable import KelpieTerminal
import Testing

struct Sample: Sendable, CustomTestStringConvertible {
    let key: SettingKey
    let text: String

    var testDescription: String {
        "\(key.rawValue)=\(text)"
    }
}

struct TerminalOptionsTests {
    private static func fixture(_ contents: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kelpie-\(UUID().uuidString).ghostty")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func config(user: String? = nil, values: SettingValues = SettingValues()) throws -> GhosttyConfig {
        let userConfig: UserConfig = try user.map { try .file(fixture($0).path) } ?? .none
        return try GhosttyConfig(user: userConfig, settings: fixture(TerminalOptions.file(for: values)), kelpie: #require(GhosttyConfig.bundled))
    }

    /// The Claude Code group of the Terminal section starts conversations and writes no Ghostty line.
    static let samples: [Sample] = BuiltInSettings.all.filter { $0.section == .terminal && $0 != .skipConversationPermissions }.flatMap { setting -> [Sample] in
        let texts: [String] = switch setting.kind {
        case .toggle: ["true", "false"]
        case let .number(range, _, _): [range.lowerBound, range.upperBound].map { String(Int($0)) }
        case let .choice(choices): choices.map(\.value)
        case let .theme(slot): ThemeCatalog.bundled.choices(for: slot).map(\.value)
        case .text, .fontFamily: ["Menlo"]
        case .host, .secret: []
        }
        return texts.map { Sample(key: setting.key, text: $0) }
    }

    @Test(arguments: samples)
    func everySettingWritesALineGhosttyLoadsWithoutComplaint(_ sample: Sample) throws {
        let values = try SettingValues().setting(sample.key, to: sample.text)

        #expect(!TerminalOptions.file(for: values).isEmpty)
        #expect(try Self.config(values: values).diagnostics == [])
    }

    @Test func readableSettingsReadBackAsTheValueKelpieWrote() throws {
        let values = try SettingValues()
            .setting("terminal.font-size", to: "16.5")
            .setting("terminal.font-thicken", to: "true")
            .setting("terminal.cursor-style", to: "block_hollow")
            .setting("terminal.cursor-blink", to: "false")
            .setting("terminal.option-as-alt", to: "left")
            .setting("terminal.copy-on-select", to: "true")
            .setting("terminal.hide-mouse-while-typing", to: "true")
        let config = try Self.config(values: values)

        for key in values.stored.keys {
            #expect(TerminalOptions.value(of: key, in: config) == values.effective(key), "\(key.rawValue)")
        }
    }

    @Test func inheritedValuesSayWhichOnesTheUsersGhosttyConfigSet() throws {
        let inherited = try TerminalOptions.inherited(
            user: Self.config(user: "font-size = 20\ncursor-style = bar\ncopy-on-select = clipboard\n"),
            defaults: Self.config(),
        )

        #expect(inherited["terminal.font-size"] == InheritedSetting(value: .number(20), isFromGhosttyConfig: true))
        #expect(inherited["terminal.cursor-style"] == InheritedSetting(value: .string("bar"), isFromGhosttyConfig: true))
        #expect(inherited["terminal.copy-on-select"] == InheritedSetting(value: .bool(true), isFromGhosttyConfig: true))
        #expect(inherited["terminal.font-thicken"] == InheritedSetting(value: .bool(false), isFromGhosttyConfig: false))
        #expect(inherited["terminal.cursor-blink"] == InheritedSetting(value: .bool(true), isFromGhosttyConfig: false))
        #expect(inherited["terminal.option-as-alt"] == InheritedSetting(value: .string("false"), isFromGhosttyConfig: false))
        #expect(inherited["terminal.padding-x"] == InheritedSetting(value: nil, isFromGhosttyConfig: false))
    }

    @Test func withoutAUserConfigTheGhosttyDefaultIsInheritedAndNotMarked() throws {
        let inherited = try TerminalOptions.inherited(user: Self.config(), defaults: Self.config())

        #expect(inherited["terminal.font-size"] == InheritedSetting(value: .number(13), isFromGhosttyConfig: false))
    }

    @Test func aKelpieFontReplacesTheUsersFontInsteadOfAddingAFallback() throws {
        let file = try TerminalOptions.file(for: SettingValues().setting("terminal.font-family", to: "Menlo"))

        #expect(file == "font-family = \"\"\nfont-family = Menlo\n")
    }

    @Test func kelpieUnitsAndNamesBecomeGhosttys() throws {
        let values = try SettingValues()
            .setting("terminal.scrollback-size", to: "100")
            .setting("terminal.copy-on-select", to: "false")
            .setting("terminal.padding-x", to: "4")

        let lines = TerminalOptions.file(for: values).split(separator: "\n")

        #expect(lines.contains("scrollback-limit-bytes = 100000000"))
        #expect(lines.contains("copy-on-select = none"))
        #expect(lines.contains("window-padding-x = 4"))
    }

    @Test func valuesThisBuildDoesNotKnowNeverReachGhostty() {
        let values = SettingValues(stored: ["terminal.ligatures": .bool(true), "terminal.font-size": .number(500)])

        #expect(TerminalOptions.file(for: values) == "")
    }
}
