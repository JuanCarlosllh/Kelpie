import AppKit
import KelpieCore
@testable import KelpieTerminal
import Testing

@MainActor
struct GhosttyTerminalsTests {
    private let terminals = GhosttyTerminals(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"])

    @Test func ghosttyCannotCloseATerminalWhoseAgentIsStillRunning() {
        var requested: [TerminalID] = []
        terminals.onCloseRequest = { requested.append($0) }

        terminals.requestClose(TerminalID(rawValue: 1), processAlive: true)
        terminals.requestClose(TerminalID(rawValue: 2), processAlive: false)

        #expect(requested == [TerminalID(rawValue: 2)])
    }

    @Test func aTerminalRefusedAfterTheLoginWaitIsNeverSpawnedSoARemovedProjectRunsNothing() async {
        await #expect(throws: TerminalError.spaceRemoved) {
            try await terminals
                .open(
                    TerminalLaunch(command: "touch /tmp/never", workingDirectory: "/", environment: [:]),
                    id: TerminalID(rawValue: 1),
                ) { () throws(TerminalError) in
                    throw .spaceRemoved
                }
        }
        #expect(terminals.status(of: TerminalID(rawValue: 1)) == nil)
    }

    @Test func aDragAtTheTopOfATerminalUnderTheTitleBarSelectsTextInsteadOfMovingTheWindow() {
        #expect(!SurfaceView(id: TerminalID(rawValue: 1)).mouseDownCanMoveWindow)
    }

    @Test func nothingOpensAfterShutdownSoQuitCannotRaceANewAgent() async {
        terminals.shutdown()

        await #expect(throws: TerminalError.terminating) {
            try await terminals.open(TerminalLaunch(command: nil, workingDirectory: "/", environment: [:]), id: TerminalID(rawValue: 1))
        }
    }

    @Test func aTitleOrFolderThatDidNotChangeReportsNothingButAFinishedCommandAlwaysDoes() async throws {
        var changes = 0
        terminals.onChange = { _ in changes += 1 }
        let id = TerminalID(rawValue: 8)
        _ = try await terminals.open(TerminalLaunch(command: "sleep 30", workingDirectory: "/", environment: [:]), id: id)

        terminals.handle(.title("vim"), from: id)
        terminals.handle(.title("vim"), from: id)
        terminals.handle(.workingDirectory("/tmp"), from: id)
        terminals.handle(.workingDirectory("/tmp"), from: id)
        #expect(changes == 2)
        terminals.handle(.commandFinished(0), from: id)
        terminals.handle(.commandFinished(0), from: id)
        #expect(changes == 4)
        #expect(terminals.status(of: id)?.title == "vim")
        terminals.shutdown()
    }

    @Test func aTerminalCountsAsBlankUntilItsProgramPrintsAndThenReportsAChange() async throws {
        var changes: [TerminalID] = []
        terminals.onChange = { changes.append($0) }
        let silent = TerminalID(rawValue: 5)
        let printing = TerminalID(rawValue: 6)
        _ = try await terminals.open(TerminalLaunch(command: "sleep 30", workingDirectory: "/", environment: [:]), id: silent)
        _ = try await terminals.open(TerminalLaunch(command: "sleep 0.3; echo ready; sleep 30", workingDirectory: "/", environment: [:]), id: printing)
        #expect(terminals.blankTerminals == [silent, printing])

        for _ in 0 ..< 100 where terminals.blankTerminals.contains(printing) {
            try await Task.sleep(for: .milliseconds(50))
        }

        #expect(terminals.blankTerminals == [silent])
        #expect(changes == [printing])
        try terminals.close(silent)
        #expect(terminals.blankTerminals.isEmpty)
        terminals.shutdown()
    }

    @Test func theBannerOfLoginIsNoOutputBecauseTheSessionSnapshotClearsIt() {
        #expect(!GhosttyTerminals.showsOutput(""))
        #expect(!GhosttyTerminals.showsOutput("Last login: Tue Nov 24 16:22:07 on ttys001\n\n   "))
        #expect(GhosttyTerminals.showsOutput("Last login: Tue Nov 24 16:22:07 on ttys001\n╭─ Claude Code"))
        #expect(GhosttyTerminals.showsOutput("~ ❯"))
    }

    @Test func focusingATerminalViewReportsItsIDSoAClickCanSelectThePane() async throws {
        var focused: [TerminalID] = []
        terminals.onFocus = { focused.append($0) }
        let id = TerminalID(rawValue: 7)
        let view = try await terminals.open(TerminalLaunch(command: "sleep 30", workingDirectory: "/", environment: [:]), id: id)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView?.addSubview(view)

        window.makeFirstResponder(view)

        #expect(focused == [id])
        terminals.shutdown()
    }
}

@MainActor
struct TerminalCursorTests {
    /// AppKit gives no arrow or I-beam before the application exists, and the app always has one before its first terminal.
    private let app = NSApplication.shared
    private let terminals = GhosttyTerminals(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"])

    @Test func aTerminalClaimsTheTextCursorSoThePointingHandOfTheSidebarNeverStaysOverIt() {
        #expect(SurfaceView(id: TerminalID(rawValue: 1)).cursor == NSCursor.iBeam)
    }

    @Test(arguments: ["pointer", "default", "crosshair"])
    func theCursorFollowsTheShapeTheProgramAsksFor(shape: String) async throws {
        let expected = try #require(["pointer": NSCursor.pointingHand, "default": .arrow, "crosshair": .crosshair][shape])
        let script = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("shape-\(UUID().uuidString).sh")
        try "printf '\\033]22;\(shape)\\007'\nsleep 30\n".write(to: script, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: script) }
        let opened = try await terminals.open(
            TerminalLaunch(command: "/bin/bash \(script.path)", workingDirectory: "/", environment: [:]), id: TerminalID(rawValue: 8),
        )
        defer { terminals.shutdown() }
        let view = try #require(opened as? SurfaceView)

        for _ in 0 ..< 50 where view.cursor != expected {
            try await Task.sleep(for: .milliseconds(100))
        }

        #expect(view.cursor == expected)
    }
}

@MainActor
struct TerminalSettingsTests {
    private let folder: URL
    private let settings: URL

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        settings = folder.appendingPathComponent("Kelpie/settings.ghostty")
    }

    private func user(_ contents: String) throws -> URL {
        let url = folder.appendingPathComponent("user.ghostty")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test func savedSettingsAreInTheConfigBeforeTheFirstTerminalOpens() throws {
        let terminals = try GhosttyTerminals(user: .none, settings: settings, values: SettingValues().setting("terminal.font-size", to: "18"))
        defer { terminals.shutdown() }

        #expect(terminals.liveValue(of: "terminal.font-size") == .number(18))
    }

    @Test func aChangeReachesTheConfigThatRunningAndNewTerminalsUse() throws {
        let terminals = GhosttyTerminals(user: .none, settings: settings, values: SettingValues())
        defer { terminals.shutdown() }

        try terminals.apply(SettingValues().setting("terminal.font-size", to: "16").setting("terminal.cursor-style", to: "bar"))

        #expect(terminals.liveValue(of: "terminal.font-size") == .number(16))
        #expect(terminals.liveValue(of: "terminal.cursor-style") == .string("bar"))
    }

    @Test func aResetFallsBackToTheGhosttyValue() throws {
        let terminals = try GhosttyTerminals(user: .none, settings: settings, values: SettingValues().setting("terminal.font-size", to: "18"))
        defer { terminals.shutdown() }

        try terminals.apply(SettingValues())

        #expect(terminals.liveValue(of: "terminal.font-size") == .number(13))
    }

    @Test func inheritedValuesIgnoreKelpieAndFollowTheUsersGhosttyConfigOnEachChange() throws {
        let file = try user("font-size = 20\n")
        let terminals = GhosttyTerminals(user: .file(file.path), settings: settings, values: SettingValues())
        defer { terminals.shutdown() }
        #expect(terminals.inherited("terminal.font-size") == InheritedSetting(value: .number(20), isFromGhosttyConfig: true))

        _ = try user("font-size = 22\n")
        try terminals.apply(SettingValues().setting("terminal.font-size", to: "16"))

        #expect(terminals.inherited("terminal.font-size") == InheritedSetting(value: .number(22), isFromGhosttyConfig: true))
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(16))
    }

    @Test func nothingIsAppliedAfterShutdownSoQuitCannotTouchAFreedEngine() {
        let terminals = GhosttyTerminals(user: .none, settings: settings, values: SettingValues())
        terminals.shutdown()

        #expect(throws: TerminalError.unavailable) { try terminals.apply(SettingValues()) }
    }
}

@MainActor
struct TerminalAppearanceTests {
    private static let kiwi = "bg=rgb:1919/1a1a/1b1b"
    private static let macOSLight = "bg=rgb:fefe/ffff/ffff"

    private let folder: URL
    private let script: URL
    private let terminals: GhosttyTerminals

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        script = folder.appendingPathComponent("background.sh")
        try """
        stty raw -echo
        while :; do
            printf '\\033]11;?\\007'
            IFS= read -r -t 1 -d $'\\a' reply
            printf 'bg=%s\\r\\n' "${reply#*;}"
            sleep 0.2
        done
        """.write(to: script, atomically: true, encoding: .utf8)
        let values = try SettingValues().setting("terminal.theme-light", to: "macos-light").setting("terminal.theme-dark", to: "minimal-kiwi")
        terminals = GhosttyTerminals(user: .none, settings: folder.appendingPathComponent("settings.ghostty"), values: values)
    }

    private func open(_ id: Int) async throws -> TerminalID {
        let id = TerminalID(rawValue: id)
        _ = try await terminals.open(TerminalLaunch(command: "/bin/bash \(script.path)", workingDirectory: "/", environment: [:]), id: id)
        return id
    }

    /// The last report wins, because the scrollback keeps the earlier ones.
    private func background(of id: TerminalID, becomes expected: String) async throws -> Bool {
        for _ in 0 ..< 100 {
            let reports = try terminals.text(of: id).components(separatedBy: .newlines).filter { $0.hasPrefix("bg=") }
            if reports.last?.trimmingCharacters(in: .whitespaces) == expected { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    @Test func aTerminalTakesTheThemeOfTheAppearanceAndSwitchesWithIt() async throws {
        defer { terminals.shutdown() }
        let runtime = try #require(terminals.runtime)
        try runtime.follow(#require(NSAppearance(named: .aqua)))
        let id = try await open(901)
        #expect(try await background(of: id, becomes: Self.macOSLight))

        try runtime.follow(#require(NSAppearance(named: .darkAqua)))
        #expect(try await background(of: id, becomes: Self.kiwi))

        let opened = try await open(902)
        #expect(try await background(of: opened, becomes: Self.kiwi))

        try runtime.follow(#require(NSAppearance(named: .aqua)))
        #expect(try await background(of: id, becomes: Self.macOSLight))
        #expect(try await background(of: opened, becomes: Self.macOSLight))
    }
}
