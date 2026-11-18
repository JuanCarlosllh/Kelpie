import Foundation
@testable import KelpieCore
import Testing

struct WorkerRosterTests {
    private func worker(_ session: String, branch: String = "b") -> OwnedWorker {
        OwnedWorker(
            session: SessionID(rawValue: session)!, project: "/src/app", worktree: "/work/app/\(branch)", branch: branch,
            started: Date(timeIntervalSince1970: 1000),
        )
    }

    @Test func theCapIsFourUntilTheUserSetsIt() throws {
        #expect(WorkerCap(values: SettingValues()).limit == 4)
        #expect(try WorkerCap(values: SettingValues().setting("orchestrator.max-workers", to: "2")).limit == 2)
        #expect(throws: CommandError.self) { try SettingValues().setting("orchestrator.max-workers", to: "0") }
        #expect(BuiltInSettings.descriptor("orchestrator.max-workers")?.section == .orchestrator)
    }

    @Test func workersAskForPermissionsUntilTheUserTurnsTheSettingOn() throws {
        #expect(!WorkerPermissions.skipped(SettingValues()))
        #expect(try WorkerPermissions.skipped(SettingValues().setting("orchestrator.skip-worker-permissions", to: "true")))
        #expect(BuiltInSettings.descriptor("orchestrator.skip-worker-permissions")?.section == .orchestrator)
    }

    @Test func theOrchestratorAsksForPermissionsUntilTheUserTurnsTheSettingOn() throws {
        #expect(!OrchestratorPermissions.skipped(SettingValues()))
        #expect(try OrchestratorPermissions.skipped(SettingValues().setting("orchestrator.skip-orchestrator-permissions", to: "true")))
        #expect(try !(OrchestratorPermissions.skipped(SettingValues().setting("orchestrator.skip-worker-permissions", to: "true"))))
        #expect(BuiltInSettings.descriptor("orchestrator.skip-orchestrator-permissions")?.section == .orchestrator)
    }

    @Test func aStartBelowTheCapGetsAPlace() throws {
        var roster = WorkerRoster([worker("aaaaaaaaaaaa")])

        try roster.reserve(cap: 2)
        roster.add(worker("bbbbbbbbbbbb"))

        #expect(roster.workers.map(\.session.rawValue) == ["aaaaaaaaaaaa", "bbbbbbbbbbbb"])
        #expect(throws: WorkerError.capReached(2)) { try roster.reserve(cap: 2) }
    }

    /// Creating the worktree takes seconds, so a second start in that time must not take the same last place.
    @Test func aStartInProgressHoldsItsPlace() throws {
        var roster = WorkerRoster([worker("aaaaaaaaaaaa")])

        try roster.reserve(cap: 2)

        #expect(throws: WorkerError.capReached(2)) { try roster.reserve(cap: 2) }
        roster.release()
        try roster.reserve(cap: 2)
    }

    @Test func aLowerCapStopsNewStartsAndKeepsTheWorkers() {
        var roster = WorkerRoster([worker("aaaaaaaaaaaa"), worker("bbbbbbbbbbbb")])

        #expect(throws: WorkerError.capReached(1)) { try roster.reserve(cap: 1) }
        #expect(roster.workers.count == 2)
    }

    @Test func aWorkerWhoseTerminalIsGoneLeavesTheRoster() throws {
        var roster = WorkerRoster([worker("aaaaaaaaaaaa"), worker("bbbbbbbbbbbb")])

        let kept = try #require(SessionID(rawValue: "bbbbbbbbbbbb"))
        let pruned = roster.keep(sessions: [kept])
        let prunedAgain = roster.keep(sessions: [kept])
        #expect(pruned && !prunedAgain)
        #expect(roster.workers.map(\.session.rawValue) == ["bbbbbbbbbbbb"])
        let removed = roster.remove(kept)
        let removedAgain = roster.remove(kept)
        #expect(removed && !removedAgain)
        #expect(roster.workers.isEmpty)
    }

    @Test func theCapErrorSaysHowToFreeAPlace() {
        #expect(WorkerError.capReached(4).description
            == "the orchestrator already owns 4 workers, the most that Maximum workers in Settings > Orchestrator allows")
    }

    /// The message of a turn outlives the next turn, so show reads the last finished one while the worker runs again.
    @Test func aFinishedTurnKeepsItsMessageUntilTheNextOneFinishes() throws {
        let owned = try #require(SessionID(rawValue: "aaaaaaaaaaaa"))
        let stranger = try #require(SessionID(rawValue: "cccccccccccc"))
        var roster = WorkerRoster([worker("aaaaaaaaaaaa"), worker("bbbbbbbbbbbb")])
        let first = Date(timeIntervalSince1970: 2000)
        let second = Date(timeIntervalSince1970: 3000)

        let planned = roster.finish(owned, message: "Planned.", at: first)
        let silent = roster.finish(owned, message: nil, at: second)
        let unknown = roster.finish(stranger, message: "x", at: second)

        #expect(planned && silent && !unknown)

        #expect(roster.workers[0].lastMessage == "Planned.")
        #expect(roster.workers[0].finished == second)
        #expect(roster.workers[1].lastMessage == nil)
    }

    @Test func aStepIsRecordedOnlyForAnOwnedWorker() throws {
        let owned = try #require(SessionID(rawValue: "aaaaaaaaaaaa"))
        let stranger = try #require(SessionID(rawValue: "cccccccccccc"))
        var roster = WorkerRoster([worker("aaaaaaaaaaaa")])

        let planned = roster.step(owned, to: "plan")
        let worked = roster.step(owned, to: "work")
        let unknown = roster.step(stranger, to: "plan")

        #expect(planned && worked && !unknown)
        #expect(roster.workers[0].step == "work")
    }

    @Test func aStepNeedsATerminalAndAName() throws {
        #expect(try WorkerStep(arguments: ["terminal": "7", "name": " review "]) == WorkerStep(terminal: TerminalID(rawValue: 7), name: "review"))
        #expect(throws: CommandError.invalidArguments("name is required, such as plan or review")) {
            try WorkerStep(arguments: ["terminal": "7", "name": " "])
        }
        #expect(throws: CommandError.invalidArguments("unknown argument step")) { try WorkerStep(arguments: ["terminal": "7", "step": "x"]) }
    }
}
