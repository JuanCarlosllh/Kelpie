import Foundation
import KelpieCore

/// The orchestrator's folder and the workers its role owns. Every change to the roster is saved at once, before its event.
@MainActor
final class Orchestration {
    let folder: any OrchestratorPreparing
    let transcripts: any TranscriptReading
    let events: WorkerEvents
    let repositories: any RepositoryCloning
    private let store: any WorkerStoring
    private(set) var roster: WorkerRoster
    /// Kept only while the app runs. After a relaunch the orchestrator sees `restarted` and asks again.
    private(set) var cloneRequests: [CloneRequest] = []
    /// Runs after each saved change, so the dashboard follows steps and finished turns.
    var onChange: (() -> Void)?
    /// Workers whose agent `worker.stop` is ending, so the end raises `stopped` rather than `ended`.
    var stopping: Set<SessionID> = []
    /// Workers whose worktree `worker.remove` is deleting, so the end of their terminal raises `removed` rather than `ended`.
    var removing: Set<SessionID> = []

    init(
        folder: any OrchestratorPreparing, store: any WorkerStoring, transcripts: any TranscriptReading, events: WorkerEvents,
        repositories: any RepositoryCloning,
    ) {
        self.folder = folder
        self.repositories = repositories
        self.store = store
        self.transcripts = transcripts
        self.events = events
        roster = WorkerRoster(store.load())
    }

    func reserve(cap: Int) throws(WorkerError) {
        try roster.reserve(cap: cap)
    }

    func release() {
        roster.release()
    }

    func add(_ worker: OwnedWorker) {
        roster.add(worker)
        saved()
    }

    func remove(_ session: SessionID, of terminal: TerminalID, as kind: WorkerEvent.Kind) {
        guard roster.remove(session) else { return }
        saved()
        events.raise(WorkerEvent(removing.contains(session) ? .removed : kind, terminal: terminal))
    }

    func finish(_ session: SessionID, of terminal: TerminalID, message: String?, at date: Date) {
        guard roster.finish(session, message: message, at: date) else { return }
        saved()
        events.raise(WorkerEvent(.turnFinished, terminal: terminal))
    }

    func step(_ session: SessionID, to name: String) {
        if roster.step(session, to: name) { saved() }
    }

    func noteQuestion(_ session: SessionID, of terminal: TerminalID, _ current: AgentStatus?, after previous: AgentStatus?) {
        guard roster.workers.contains(where: { $0.session == session }),
              let event = WorkerQuestion.asked(current, after: previous, of: terminal) else { return }
        events.raise(event)
    }

    /// A lost host keeps its agent for a resume, and a relaunch starts with no agent, so neither ends a worker.
    func noteAgent(_ session: SessionID, of terminal: TerminalID, _ update: SessionUpdate, after previous: AgentStatus?) {
        guard case .agent(nil) = update, previous != nil, !stopping.contains(session) else { return }
        remove(session, of: terminal, as: .ended)
    }

    func ask(_ session: SessionID, of terminal: TerminalID, summary: String) throws(CommandError) {
        try roster.ask(session, of: terminal, summary: summary, at: Date())
        saved()
    }

    func decide(_ session: SessionID, _ decision: ApprovalDecision) throws(CommandError) {
        _ = try roster.decide(session, of: decision.terminal)
        saved()
        events.raise(decision.event)
    }

    func askClone(_ request: CloneRequest) {
        cloneRequests.removeAll { CloneRequest.sameRepository($0.url, request.url) }
        cloneRequests.append(request)
        onChange?()
    }

    func cloneRequest(for url: String) -> CloneRequest? {
        cloneRequests.first { CloneRequest.sameRepository($0.url, url) }
    }

    /// Drops the request and wakes the orchestrator with the user's decision.
    func settleClone(_ url: String, details: [String: String]) {
        guard let request = cloneRequest(for: url) else { return }
        cloneRequests.removeAll { $0 == request }
        onChange?()
        events.raise(WorkerEvent(.clone, terminal: nil, details: details.merging(["url": request.url]) { $1 }))
    }

    func keep(sessions: Set<SessionID>) {
        if roster.keep(sessions: sessions) { saved() }
    }

    private func saved() {
        store.save(roster.workers)
        onChange?()
    }
}
