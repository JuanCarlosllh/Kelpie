import Foundation
import GhosttyKit
import KelpieCore
@testable import KelpieTerminal
import Testing

struct GhosttyConfigTests {
    private static func fixture(_ contents: String) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kelpie-\(UUID().uuidString).ghostty")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private static func kelpie() throws -> URL {
        try #require(GhosttyConfig.bundled)
    }

    private func consumes(_ config: GhosttyConfig, command character: Character, keycode: UInt32) -> Bool {
        String(character).withCString { text in
            let key = ghostty_input_key_s(
                action: GHOSTTY_ACTION_PRESS,
                mods: GHOSTTY_MODS_SUPER,
                consumed_mods: GHOSTTY_MODS_NONE,
                keycode: keycode,
                text: text,
                unshifted_codepoint: character.unicodeScalars.first?.value ?? 0,
                composing: false,
            )
            return config.binds(key)
        }
    }

    @Test func kelpieOwnConfigIsValid() throws {
        let config = try GhosttyConfig(user: .none, kelpie: Self.kelpie())

        #expect(config.diagnostics.isEmpty)
    }

    @Test func kelpieMenusKeepTheirShortcutsEvenWhenTheUserBindsThem() throws {
        let user = try Self.fixture("keybind = super+n=new_window\nkeybind = super+q=quit\n")
        let config = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())

        #expect(!consumes(config, command: "n", keycode: 45))
        #expect(!consumes(config, command: "q", keycode: 12))
        #expect(!consumes(config, command: "w", keycode: 13))
        #expect(!consumes(config, command: "t", keycode: 17))
    }

    @Test func copyStaysWithTheTerminal() throws {
        let config = try GhosttyConfig(user: .none, kelpie: Self.kelpie())

        #expect(consumes(config, command: "c", keycode: 8))
    }

    @Test func aBrokenUserConfigIsReportedButStillLoads() throws {
        let user = try Self.fixture("font-size = banana\nkeybind = super+y=not_an_action\n")
        let config = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())

        #expect(!config.diagnostics.isEmpty)
    }

    @Test func turningTheUserConfigOffSkipsIt() {
        #expect(UserConfig(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"]) == .none)
        #expect(UserConfig(environment: [:]) == .defaultFiles)
    }

    @Test func aMissingKelpieConfigMakesTheEngineUnavailableInsteadOfCrashing() {
        #expect(throws: TerminalError.unavailable) {
            try GhosttyConfig(user: .none, kelpie: URL(fileURLWithPath: "/no/such/kelpie.ghostty"))
        }
    }

    @MainActor
    @Test func theRuntimeStartsWithKelpieConfig() throws {
        let runtime = try GhosttyRuntime.start(user: .none, kelpie: Self.kelpie())

        #expect(runtime.diagnostics.isEmpty)
    }
}
