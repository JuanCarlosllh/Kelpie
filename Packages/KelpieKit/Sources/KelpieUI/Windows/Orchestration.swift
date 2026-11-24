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
    /// The activity that belongs to no worker, such as clones and workers that left.
    private(set) var activity: [ActivityEntry]
    /// Kept only while the app runs. After a relaunch the orchestrator sees `restarted` and asks again.
    private(set) var cloneRequests: [CloneRequest] = []
    /// Runs after each saved change, so the dashboard follows steps and finished turns.
    var onChange: (() -> Void)?
    /// Workers whose agent `worker.stop` is ending, so the end raises `stopped` rather than `ended`.
    var stopping: Set<SessionID> = []
    /// The turn, by the time it ended, whose stall each worker already raised.
    var raisedStalls: [SessionID: Date] = [:]
    var stallTask: Task<Void, Never>?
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
        activity = store.loadActivity()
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
        guard let worker = roster.worker(session), roster.remove(session) else { return }
        let reported = removing.contains(session) ? WorkerEvent.Kind.removed : kind
        saved()
        noteOrchestrator(.left(reported, branch: worker.branch, at: Date()))
        events.raise(WorkerEvent(reported, terminal: terminal))
    }

    func finish(_ session: SessionID, of terminal: TerminalID, message: String?, at date: Date) {
        guard roster.finish(session, message: message, at: date) else { return }
        saved()
        raise(WorkerEvent(.turnFinished, terminal: terminal), for: session)
    }

    /// Records the event in the worker's activity, then wakes the orchestrator. A session that is no worker records nothing.
    func raise(_ event: WorkerEvent, for session: SessionID) {
        let message = roster.worker(session)?.lastMessage
        if let entry = ActivityEntry.event(event, lastMessage: message, at: Date()) { note(session, entry) }
        events.raise(event)
    }

    func note(_ session: SessionID, _ entry: ActivityEntry) {
        if roster.note(session, entry) { saved() }
    }

    func hasNoted(_ entry: ActivityEntry, for session: SessionID) -> Bool {
        roster.worker(session)?.activity?.contains { $0.actor == entry.actor && $0.line == entry.line } ?? false
    }

    func noteOrchestrator(_ entry: ActivityEntry) {
        activity.append(entry, keepingAtMost: ActivityEntry.limit)
        store.saveActivity(activity)
        onChange?()
    }

    func step(_ session: SessionID, to name: String) {
        if roster.step(session, to: name) { saved() }
    }

    func noteQuestion(_ session: SessionID, of terminal: TerminalID, _ current: AgentStatus?, after previous: AgentStatus?) {
        guard roster.workers.contains(where: { $0.session == session }),
              let event = WorkerQuestion.asked(current, after: previous, of: terminal) else { return }
        raise(event, for: session)
    }

    /// A lost host keeps its agent for a resume, and a relaunch starts with no agent, so neither ends a worker.
    func noteAgent(_ session: SessionID, of terminal: TerminalID, _ update: SessionUpdate, after previous: AgentStatus?) {
        guard case .agent(nil) = update, previous != nil, !stopping.contains(session) else { return }
        remove(session, of: terminal, as: .ended)
    }

    func ask(_ session: SessionID, of terminal: TerminalID, summary: String) throws(CommandError) {
        try roster.ask(session, of: terminal, summary: summary, at: Date())
        _ = roster.note(session, .askedApproval(summary, at: Date()))
        saved()
    }

    func decide(_ session: SessionID, _ decision: ApprovalDecision) throws(CommandError) {
        _ = try roster.decide(session, of: decision.terminal)
        saved()
        raise(decision.event, for: session)
    }

    func askClone(_ request: CloneRequest) {
        cloneRequests.removeAll { CloneRequest.sameRepository($0.url, request.url) }
        cloneRequests.append(request)
        noteOrchestrator(.cloneRequested(request.url, reason: request.reason, at: Date()))
    }

    func cloneRequest(for url: String) -> CloneRequest? {
        cloneRequests.first { CloneRequest.sameRepository($0.url, url) }
    }

    /// Drops the request and wakes the orchestrator with the user's decision.
    func settleClone(_ url: String, details: [String: String]) {
        guard let request = cloneRequest(for: url) else { return }
        cloneRequests.removeAll { $0 == request }
        let event = WorkerEvent(.clone, terminal: nil, details: details.merging(["url": request.url]) { $1 })
        if let entry = ActivityEntry.event(event, lastMessage: nil, at: Date()) { noteOrchestrator(entry) }
        events.raise(event)
    }

    func keep(sessions: Set<SessionID>) {
        if roster.keep(sessions: sessions) { saved() }
    }

    private func saved() {
        store.save(roster.workers)
        onChange?()
    }
}
