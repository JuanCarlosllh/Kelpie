import Foundation
@testable import KelpieCore
import Testing

@MainActor
struct WorkerEventsTests {
    private func event(_ kind: WorkerEvent.Kind, _ terminal: Int) -> WorkerEvent {
        WorkerEvent(kind, terminal: TerminalID(rawValue: terminal))
    }

    private func worker(_ terminal: Int, _ state: String?) -> WorkerSnapshot {
        let pullRequest = state.map { WorkerPullRequest(number: 42, url: "https://github.com/acme/app/pull/42", state: $0, checks: "success") }
        return WorkerSnapshot(terminal: TerminalID(rawValue: terminal), project: "app", worktree: "/w", branch: "x", agent: .done, pullRequest: pullRequest)
    }

    @Test func aPullRequestThatTurnsMergedWakesTheOrchestratorOnce() {
        let before = [worker(3, "open"), worker(5, nil), worker(7, "merged")]
        let after = [worker(3, "merged"), worker(5, "merged"), worker(7, "merged"), worker(9, "merged")]

        #expect(WorkerEvent.merges(from: before, to: after).map(\.line) == ["merged terminal=3 number=42", "merged terminal=5 number=42"])
        #expect(WorkerEvent.merges(from: after, to: after).isEmpty)
    }

    @Test func eachPullRequestOfATaskThatTurnsMergedWakesTheOrchestrator() {
        func task(_ states: [Int: String]) -> WorkerSnapshot {
            let pullRequests = states.keys.sorted().map { WorkerPullRequest(
                number: $0,
                url: "https://github.com/acme/app/pull/\($0)",
                state: states[$0]!,
                checks: nil,
            ) }
            return WorkerSnapshot(
                terminal: TerminalID(rawValue: 3),
                project: "app",
                worktree: "/w",
                branch: "ACME-7/a",
                agent: .done,
                pullRequests: pullRequests,
            )
        }
        let before = task([1: "merged", 2: "open", 3: "open"])
        let after = task([1: "merged", 2: "merged", 3: "open", 4: "merged"])

        #expect(WorkerEvent.merges(from: [before], to: [after]).map(\.line) == ["merged terminal=3 number=2", "merged terminal=3 number=4"])
    }

    /// A wait that just returned is about to wake the orchestrator, so its turn may end until it starts the next one.
    @Test func aRunningWaitOrOneThatJustAnsweredListens() async {
        let events = WorkerEvents()
        #expect(!events.isListening(at: .now))

        let wait = Task { await events.next() }
        for _ in 0 ..< 1000 where !events.isListening(at: .now) {
            await Task.yield()
        }
        #expect(events.isListening(at: .now + .seconds(60)))
        events.raise(event(.turnFinished, 3))
        _ = await wait.value

        let answered = ContinuousClock.now
        #expect(events.isListening(at: answered))
        #expect(!events.isListening(at: answered + WorkerEvents.answerGrace + .seconds(1)))
    }

    @Test func theQueueCountsEventsUntilAWaitTakesThem() async {
        let events = WorkerEvents()

        events.raise(event(.turnFinished, 3))
        events.raise(event(.ended, 5))
        #expect(events.queued == 2)
        _ = await events.next()

        #expect(events.queued == 0)
    }

    @Test func eventsRaisedWhileNoWaitRunsComeBackInOrderOnTheNextWait() async {
        let events = WorkerEvents()

        events.raise(event(.turnFinished, 3))
        events.raise(event(.ended, 5))

        #expect(await events.next() == [event(.turnFinished, 3), event(.ended, 5)])
    }

    @Test func aRunningWaitWakesWithTheNextEventAndLeavesLaterOnesQueued() async {
        let events = WorkerEvents()
        let wait = Task { await events.next() }
        await Task.yield()

        events.raise(event(.stopped, 2))
        events.raise(event(.ended, 4))

        #expect(await wait.value == [event(.stopped, 2)])
        #expect(await events.next() == [event(.ended, 4)])
    }

    @Test func aCancelledWaitTakesNothing() async {
        let events = WorkerEvents()
        let wait = Task { await events.next() }
        await Task.yield()

        wait.cancel()
        #expect(await wait.value == [])
        events.raise(event(.turnFinished, 1))

        #expect(await events.next() == [event(.turnFinished, 1)])
    }

    @Test func eventsAWaitCouldNotDeliverComeBeforeNewerOnes() async {
        let events = WorkerEvents()
        events.raise(event(.ended, 9))

        events.putBack([event(.turnFinished, 7), event(.stopped, 8)])

        #expect(await events.next() == [event(.turnFinished, 7), event(.stopped, 8), event(.ended, 9)])
    }

    @Test func eventsPutBackWakeAWaitThatRunsMeanwhile() async {
        let events = WorkerEvents()
        let wait = Task { await events.next() }
        await Task.yield()

        events.putBack([event(.turnFinished, 7), event(.stopped, 8)])

        #expect(await wait.value == [event(.turnFinished, 7), event(.stopped, 8)])
    }

    @Test func twoWaitsTakeEventsInTheOrderTheyStarted() async {
        let events = WorkerEvents()
        let first = Task { await events.next() }
        await Task.yield()
        let second = Task { await events.next() }
        await Task.yield()

        events.raise(event(.turnFinished, 1))
        events.raise(event(.turnFinished, 2))

        #expect(await first.value == [event(.turnFinished, 1)])
        #expect(await second.value == [event(.turnFinished, 2)])
    }

    @Test(arguments: [
        (WorkerEvent(.turnFinished, terminal: TerminalID(rawValue: 7)), "turn-finished terminal=7"),
        (
            WorkerEvent(.stopped, terminal: TerminalID(rawValue: 12), details: ["workflow": "plan", "decision": "granted"]),
            "stopped terminal=12 decision=granted workflow=plan",
        ),
        (
            WorkerEvent(.ended, terminal: TerminalID(rawValue: 3), details: ["note": "looks \"fine\" now", "empty": ""]),
            #"ended terminal=3 empty="" note="looks \"fine\" now""#,
        ),
    ])
    func eachEventIsOneParseableLine(event: WorkerEvent, line: String) {
        #expect(event.line == line)
    }
}
