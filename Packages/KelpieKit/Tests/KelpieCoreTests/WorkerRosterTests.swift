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
}
