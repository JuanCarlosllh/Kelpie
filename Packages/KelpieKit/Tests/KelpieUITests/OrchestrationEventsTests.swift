import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing

private struct NoTranscripts: TranscriptReading {
    func lastMessage(of _: String) async -> String? { nil }
}

private struct NoRepositories: RepositoryCloning {
    func clone(_: String, to _: String) async throws(CloneError) {}
    func remote(of _: String) async -> String? { nil }
}

@MainActor
final class OrchestrationEventsTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kelpie-events-\(UUID().uuidString)")
    private let events = WorkerEvents()
    private let session = SessionID(rawValue: "aaaaaaaaaaaa")!
    private let terminal = TerminalID(rawValue: 6)
    private lazy var store = WorkerFile(url: directory.appendingPathComponent("workers.json"))
    private lazy var orchestration = Orchestration(
        folder: OrchestratorFolder(folder: directory.path, workflows: directory.path + "/workflows", socket: "/tmp/o.sock", command: "claude"),
        store: store,
        transcripts: NoTranscripts(),
        events: events,
        repositories: NoRepositories(),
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

    /// A second request for the same repository replaces the first, so the user decides once.
    @Test func aCloneDecisionWakesTheOrchestratorOnceWithTheProject() async {
        orchestration.askClone(CloneRequest(url: "git@github.com:acme/app.git", reason: "first", raised: Date()))
        orchestration.askClone(CloneRequest(url: "git@github.com:acme/app", reason: "again", raised: Date()))

        orchestration.settleClone("git@github.com:acme/app.git", details: ["decision": "granted", "project": "app"])
        orchestration.settleClone("git@github.com:acme/app.git", details: ["decision": "refused"])

        #expect(await queued() == ["clone decision=granted project=app url=git@github.com:acme/app"])
        #expect(orchestration.cloneRequests.isEmpty)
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

    @Test func aTerminalThatEndsWhileItsWorktreeIsRemovedSaysRemoved() async {
        own()
        orchestration.removing.insert(session)

        orchestration.remove(session, of: terminal, as: .ended)

        #expect(await queued() == ["removed terminal=6"])
        #expect(store.load().isEmpty)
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

    @Test func anApprovalWaitsAcrossALaunchAndItsDecisionWakesTheOrchestrator() async throws {
        own()

        try orchestration.ask(session, of: terminal, summary: "Plan ready")
        #expect(store.load().first?.approval?.summary == "Plan ready")

        try orchestration.decide(session, ApprovalDecision(terminal: terminal, granted: false, note: "Split story 2"))

        #expect(await queued() == [#"approval terminal=6 decision=refused note="Split story 2""#])
        #expect(store.load().first?.approval == nil)
    }

    @Test func aDecisionWithoutAnApprovalRaisesNothing() async {
        own()

        #expect(throws: CommandError.self) { try orchestration.decide(session, ApprovalDecision(terminal: terminal, granted: true, note: nil)) }
        #expect(await queued() == [])
    }

    private func waiting(on kind: AgentChoices.Kind) -> AgentStatus {
        let choices = AgentChoices(kind: kind, labels: ["Yes", "No"])
        return AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: .waiting, since: Date(timeIntervalSince1970: 1_762_850_000.5), processID: 10,
            agentSession: "one", detail: AgentDetail(question: "Ship it?", choices: choices),
        )
    }

    @Test func aQuestionOfAWorkerWakesTheOrchestratorOncePerWait() async {
        own()

        orchestration.noteQuestion(session, of: terminal, waiting(on: .question), after: nil)
        orchestration.noteQuestion(session, of: terminal, waiting(on: .question), after: waiting(on: .question))
        orchestration.noteQuestion(session, of: terminal, waiting(on: .permission), after: nil)

        #expect(await queued() == ["question terminal=6 options=2 wait=1762850000500"])
    }

    private let idle = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .idle, since: Date(), processID: 10, agentSession: "one")

    @Test func anAgentThatEndsWhileItsTerminalStaysEndsItsWorker() async {
        own()

        orchestration.noteAgent(session, of: terminal, .agent(nil), after: idle)

        #expect(await queued() == ["ended terminal=6"])
        #expect(store.load().isEmpty)
    }

    @Test func aLostHostKeepsTheWorkerForItsResume() async {
        own()

        orchestration.noteAgent(session, of: terminal, .lost, after: idle)

        #expect(await queued() == [])
        #expect(store.load().count == 1)
    }

    /// A relaunch starts with no agents, so its first reports, with or without an agent, end nothing.
    @Test func aRelaunchEndsNoWorker() async {
        own()

        orchestration.noteAgent(session, of: terminal, .agent(nil), after: nil)
        orchestration.noteAgent(session, of: terminal, .agent(idle), after: nil)

        #expect(await queued() == [])
        #expect(store.load().count == 1)
    }

    @Test func anAgentThatEndsBecauseOfAStopRaisesOnlyTheStop() async {
        own()

        orchestration.stopping.insert(session)
        orchestration.noteAgent(session, of: terminal, .agent(nil), after: idle)
        orchestration.remove(session, of: terminal, as: .stopped)

        #expect(await queued() == ["stopped terminal=6"])
    }

    @Test func terminalsAndTurnsOfOtherAgentsRaiseNothing() async {
        orchestration.finish(session, of: terminal, message: "done", at: Date())
        orchestration.remove(session, of: terminal, as: .ended)
        orchestration.noteQuestion(session, of: terminal, waiting(on: .question), after: nil)
        orchestration.noteAgent(session, of: terminal, .agent(nil), after: idle)

        #expect(await queued() == [])
    }

    private func lines(_ entries: [ActivityEntry]) -> [String] {
        entries.map { "\($0.actor.rawValue): \($0.line)" + ($0.detail.map { " (\($0))" } ?? "") }
    }

    @Test func aWorkersEventsGoToItsOwnActivityAndAreSaved() throws {
        own()

        orchestration.finish(session, of: terminal, message: "Plan ready.\nDetails", at: Date())
        try orchestration.ask(session, of: terminal, summary: "Approve the plan")
        try orchestration.decide(session, ApprovalDecision(terminal: terminal, granted: true, note: "go"))
        orchestration.note(session, .step("work", at: Date()))

        #expect(lines(store.load().first?.activity ?? []) == [
            "worker: Finished its turn (Plan ready.)",
            "orchestrator: Asked you to approve (Approve the plan)",
            "you: Granted the approval (go)",
            "orchestrator: Moved to step work",
        ])
    }

    @Test func aWorkerThatLeavesIsRecordedInTheOrchestratorsActivity() {
        own()

        orchestration.remove(session, of: terminal, as: .stopped)

        #expect(lines(orchestration.activity) == ["orchestrator: Stopped the worker on x"])
        #expect(lines(store.loadActivity()) == ["orchestrator: Stopped the worker on x"])
    }

    @Test func clonesGoToTheOrchestratorsActivity() {
        orchestration.askClone(CloneRequest(url: "git@github.com:acme/app.git", reason: "BIL-88 lives there", raised: Date()))
        orchestration.settleClone("git@github.com:acme/app.git", details: ["decision": "granted", "project": "app"])

        #expect(lines(orchestration.activity) == [
            "orchestrator: Asked to clone git@github.com:acme/app.git (BIL-88 lives there)",
            "you: Allowed the clone of git@github.com:acme/app.git (app)",
        ])
    }

    @Test func anEventOfAnotherAgentRecordsNothing() {
        orchestration.raise(WorkerEvent(.merged, terminal: terminal, details: ["number": "4"]), for: session)

        #expect(orchestration.activity.isEmpty)
    }

    @Test func theOrchestratorsActivityComesBackAfterARelaunch() {
        orchestration.noteOrchestrator(.launched(at: Date()))

        let relaunched = Orchestration(
            folder: OrchestratorFolder(folder: directory.path, workflows: directory.path + "/workflows", socket: "/tmp/o.sock", command: "claude"),
            store: WorkerFile(url: directory.appendingPathComponent("workers.json")),
            transcripts: NoTranscripts(),
            events: WorkerEvents(),
            repositories: NoRepositories(),
        )

        #expect(lines(relaunched.activity) == ["kelpie: Kelpie started (The orchestrator waits again after kelpie wait prints restarted)"])
    }
}
