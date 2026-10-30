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
