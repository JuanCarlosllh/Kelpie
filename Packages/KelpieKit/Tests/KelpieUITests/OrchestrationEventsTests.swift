import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing

private struct NoTranscripts: TranscriptReading {
    func lastMessage(of _: String) async -> String? { nil }
}

@MainActor
final class OrchestrationEventsTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kelpie-events-\(UUID().uuidString)")
    private let events = WorkerEvents()
    private let session = SessionID(rawValue: "aaaaaaaaaaaa")!
    private let terminal = TerminalID(rawValue: 6)
    private lazy var store = WorkerFile(url: directory.appendingPathComponent("workers.json"))
    private lazy var orchestration = Orchestration(
        folder: OrchestratorFolder(folder: directory.path, socket: "/tmp/o.sock", command: "claude"),
        store: store,
        transcripts: NoTranscripts(),
        events: events,
    )

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func own() {
        orchestration.add(OwnedWorker(session: session, project: "/src/app", worktree: "/w/app/x", branch: "x", started: Date()))
    }

    private func queued() async -> [String] {
        events.raise(WorkerEvent(.ended, terminal: TerminalID(rawValue: 999)))
        return await events.next().dropLast().map(\.line)
    }

    @Test func aFinishedTurnIsSavedBeforeItWakesTheOrchestrator() async {
        own()

        orchestration.finish(session, of: terminal, message: "done", at: Date())

        #expect(await queued() == ["turn-finished terminal=6"])
        #expect(store.load().first?.lastMessage == "done")
    }

    @Test func aTerminalThatEndsEndsItsWorker() async {
        own()

        orchestration.remove(session, of: terminal, as: .ended)

        #expect(await queued() == ["ended terminal=6"])
        #expect(store.load().isEmpty)
    }

    @Test func aStoppedWorkerSaysSo() async {
        own()

        orchestration.remove(session, of: terminal, as: .stopped)

        #expect(await queued() == ["stopped terminal=6"])
    }

    @Test func aStepIsSavedForTheNextLaunchAndWakesNobody() async {
        own()
        var changes = 0
        orchestration.onChange = { changes += 1 }

        orchestration.step(session, to: "review")

        #expect(await queued() == [])
        #expect(store.load().first?.step == "review")
        #expect(changes == 1)
    }

    @Test func terminalsAndTurnsOfOtherAgentsRaiseNothing() async {
        orchestration.finish(session, of: terminal, message: "done", at: Date())
        orchestration.remove(session, of: terminal, as: .ended)

        #expect(await queued() == [])
    }
}
