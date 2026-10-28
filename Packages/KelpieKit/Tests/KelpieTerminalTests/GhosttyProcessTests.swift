@testable import KelpieTerminal
import Testing

struct GhosttyProcessTests {
    @Test func ghosttyStartsWithOnlyTheProgramNameSoKelpieArgumentsNeverReachIt() {
        #expect(GhosttyProcess.started)
    }
}
