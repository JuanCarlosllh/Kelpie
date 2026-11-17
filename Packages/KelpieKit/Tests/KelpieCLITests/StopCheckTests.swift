import Foundation
@testable import KelpieCLI
import KelpieControl
import Testing

struct StopCheckTests {
    @Test func aTurnEndsWhileAWaitListens() {
        #expect(StopCheck.reason(isActive: false, after: .success(.listening(isListening: true, queued: 0))) == nil)
    }

    @Test func aTurnWithoutAWaitIsHeldAndToldWhatQueued() throws {
        let reason = try #require(StopCheck.reason(isActive: false, after: .success(.listening(isListening: false, queued: 2))))

        #expect(reason.contains("kelpie wait"))
        #expect(reason.contains("run_in_background"))
        #expect(reason.contains("2 worker events are queued"))
    }

    /// Claude Code sets stop_hook_active on the stop that follows a held one, and a lost Kelpie can wake no one.
    @Test func aSecondStopOrALostKelpieNeverHoldsTheTurn() {
        #expect(StopCheck.reason(isActive: true, after: .success(.listening(isListening: false, queued: 1))) == nil)
        #expect(StopCheck.reason(isActive: false, after: .failure(.closed)) == nil)
        #expect(StopCheck.reason(isActive: false, after: .success(.failure(reason: .expired))) == nil)
    }

    @Test func theHookInputSaysWhetherAStopWasAlreadyHeld() {
        #expect(StopCheck.isActive(Data(#"{"hook_event_name":"Stop","stop_hook_active":true}"#.utf8)))
        #expect(!StopCheck.isActive(Data(#"{"hook_event_name":"Stop","stop_hook_active":false}"#.utf8)))
        #expect(!StopCheck.isActive(Data()))
    }
}
