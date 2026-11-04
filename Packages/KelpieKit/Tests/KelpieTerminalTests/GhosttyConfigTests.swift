import Foundation
import GhosttyKit
import KelpieCore
@testable import KelpieTerminal
import Testing

struct Shortcut: Sendable, CustomTestStringConvertible {
    enum Modifier: Sendable { case shift, control, option }

    let name: String
    let keycode: UInt32
    let character: String
    let modifiers: [Modifier]

    var testDescription: String {
        name
    }

    var mods: ghostty_input_mods_e {
        modifiers.reduce(GHOSTTY_MODS_SUPER) { mods, modifier in
            let flag = switch modifier {
            case .shift: GHOSTTY_MODS_SHIFT
            case .control: GHOSTTY_MODS_CTRL
            case .option: GHOSTTY_MODS_ALT
            }
            return ghostty_input_mods_e(rawValue: mods.rawValue | flag.rawValue)
        }
    }
}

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

    static let paneShortcuts: [Shortcut] = [
        Shortcut(name: "split right", keycode: 2, character: "d", modifiers: []),
        Shortcut(name: "split down", keycode: 2, character: "d", modifiers: [.shift]),
        Shortcut(name: "previous pane", keycode: 33, character: "[", modifiers: []),
        Shortcut(name: "next pane", keycode: 30, character: "]", modifiers: []),
        Shortcut(name: "previous tab", keycode: 33, character: "[", modifiers: [.shift]),
        Shortcut(name: "next tab", keycode: 30, character: "]", modifiers: [.shift]),
        Shortcut(name: "equalize", keycode: 24, character: "=", modifiers: [.control]),
        Shortcut(name: "zoom", keycode: 36, character: "", modifiers: [.shift]),
    ] + [(123, "left"), (124, "right"), (125, "down"), (126, "up")].flatMap { keycode, side in
        [
            Shortcut(name: "focus \(side)", keycode: UInt32(keycode), character: "", modifiers: [.option]),
            Shortcut(name: "resize \(side)", keycode: UInt32(keycode), character: "", modifiers: [.control]),
        ]
    }

    private func consumes(_ config: GhosttyConfig, _ shortcut: Shortcut) -> Bool {
        shortcut.character.withCString { text in
            let key = ghostty_input_key_s(
                action: GHOSTTY_ACTION_PRESS,
                mods: shortcut.mods,
                consumed_mods: GHOSTTY_MODS_NONE,
                keycode: shortcut.keycode,
                text: shortcut.character.isEmpty ? nil : text,
                unshifted_codepoint: shortcut.character.unicodeScalars.first?.value ?? 0,
                composing: false,
            )
            return config.binds(key)
        }
    }

    @Test(arguments: paneShortcuts)
    func paneShortcutsReachKelpieMenusEvenWhenTheUserBindsThem(_ shortcut: Shortcut) throws {
        let user = try Self.fixture("keybind = super+alt+arrow_left=goto_split:left\nkeybind = super+shift+enter=toggle_split_zoom\n")
        let defaults = try GhosttyConfig(user: .none, kelpie: Self.kelpie())
        let custom = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())

        #expect(!consumes(defaults, shortcut))
        #expect(!consumes(custom, shortcut))
    }

    static let historyShortcuts: [Shortcut] = [
        Shortcut(name: "back", keycode: 33, character: "[", modifiers: [.control]),
        Shortcut(name: "forward", keycode: 30, character: "]", modifiers: [.control]),
    ]

    /// Ghostty does not bind these by default, so only a user binding could take them from the Go menu.
    @Test(arguments: historyShortcuts)
    func historyShortcutsReachKelpieMenusEvenWhenTheUserBindsThem(_ shortcut: Shortcut) throws {
        let user = try Self.fixture("keybind = super+ctrl+[=goto_split:previous\nkeybind = super+ctrl+]=goto_split:next\n")
        let custom = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())
        let ghostty = try GhosttyConfig(user: .none, kelpie: URL(fileURLWithPath: Self.fixture("")))

        #expect(!consumes(custom, shortcut))
        #expect(!consumes(ghostty, shortcut))
    }

    @Test func theInspectorShortcutReachesTheViewMenuEvenWhenTheUserBindsIt() throws {
        let shortcut = Shortcut(name: "inspector", keycode: 34, character: "i", modifiers: [.control])
        let user = try Self.fixture("keybind = super+ctrl+i=inspector:toggle\n")
        let defaults = try GhosttyConfig(user: .none, kelpie: Self.kelpie())
        let custom = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())

        #expect(!consumes(defaults, shortcut))
        #expect(!consumes(custom, shortcut))
    }

    static let settingsShortcuts: [Shortcut] = [
        Shortcut(name: "settings", keycode: 43, character: ",", modifiers: []),
        Shortcut(name: "reload config", keycode: 43, character: ",", modifiers: [.shift]),
    ]

    @Test(arguments: settingsShortcuts)
    func theSettingsShortcutReachesKelpieInsteadOfOpeningTheGhosttyConfig(_ shortcut: Shortcut) throws {
        let user = try Self.fixture("keybind = super+,=open_config\nkeybind = super+shift+,=reload_config\n")
        let defaults = try GhosttyConfig(user: .none, kelpie: Self.kelpie())
        let custom = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())

        #expect(!consumes(defaults, shortcut))
        #expect(!consumes(custom, shortcut))
    }

    static let browserShortcuts: [Shortcut] = [
        Shortcut(name: "new browser tab", keycode: 17, character: "t", modifiers: [.shift]),
        Shortcut(name: "reload page", keycode: 15, character: "r", modifiers: []),
        Shortcut(name: "open location", keycode: 37, character: "l", modifiers: []),
        Shortcut(name: "web inspector", keycode: 34, character: "i", modifiers: [.option]),
    ]

    @Test(arguments: browserShortcuts)
    func browserShortcutsReachKelpieMenusEvenWhenTheUserBindsThem(_ shortcut: Shortcut) throws {
        let user = try Self.fixture(
            "keybind = super+shift+t=new_tab\nkeybind = super+r=reload_config\nkeybind = super+l=clear_screen\nkeybind = super+alt+i=inspector:toggle\n",
        )
        let defaults = try GhosttyConfig(user: .none, kelpie: Self.kelpie())
        let custom = try GhosttyConfig(user: .file(user), kelpie: Self.kelpie())

        #expect(!consumes(defaults, shortcut))
        #expect(!consumes(custom, shortcut))
    }

    /// Ghostty's undo and its own inspector take these two unless Kelpie's config gives them back to the menus.
    @Test func newBrowserTabAndWebInspectorAreGhosttyBindingsWithoutKelpieConfig() throws {
        let ghostty = try GhosttyConfig(user: .none, kelpie: URL(fileURLWithPath: Self.fixture("")))

        #expect(consumes(ghostty, Self.browserShortcuts[0]))
        #expect(consumes(ghostty, Self.browserShortcuts[3]))
    }

    @Test func theseKeysAreGhosttyBindingsWithoutKelpieConfig() throws {
        let ghostty = try GhosttyConfig(user: .none, kelpie: URL(fileURLWithPath: Self.fixture("")))

        #expect((Self.paneShortcuts + Self.settingsShortcuts).allSatisfy { consumes(ghostty, $0) })
    }

    @Test func aKelpieSettingBeatsTheUsersGhosttyValueAndTheBundledUnbindsStillWin() throws {
        let user = try Self.fixture("font-size = 20\nkeybind = super+t=new_tab\n")
        let settings = try URL(fileURLWithPath: Self.fixture("font-size = 16\n"))
        let config = try GhosttyConfig(user: .file(user), settings: settings, kelpie: Self.kelpie())

        #expect(config.float("font-size") == 16)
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
