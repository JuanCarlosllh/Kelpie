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
            try await terminals.open(TerminalLaunch(command: "touch /tmp/never", workingDirectory: "/", environment: [:])) { () throws(TerminalError) in
                throw .spaceRemoved
            }
        }
        #expect(terminals.status(of: TerminalID(rawValue: 1)) == nil)
    }

    @Test func nothingOpensAfterShutdownSoQuitCannotRaceANewAgent() async {
        terminals.shutdown()

        await #expect(throws: TerminalError.terminating) {
            try await terminals.open(TerminalLaunch(command: nil, workingDirectory: "/", environment: [:]))
        }
    }
}
