import Foundation
import KelpieCore

/// The orchestrator's folder and the workers its role owns. Every change to the roster is saved at once, before its event.
@MainActor
final class Orchestration {
    let folder: any OrchestratorPreparing
    let transcripts: any TranscriptReading
    let events: WorkerEvents
    private let store: any WorkerStoring
    private(set) var roster: WorkerRoster

    init(folder: any OrchestratorPreparing, store: any WorkerStoring, transcripts: any TranscriptReading, events: WorkerEvents) {
        self.folder = folder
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
        store.save(roster.workers)
    }

    func remove(_ session: SessionID, of terminal: TerminalID, as kind: WorkerEvent.Kind) {
        guard roster.remove(session) else { return }
        store.save(roster.workers)
        events.raise(WorkerEvent(kind, terminal: terminal))
    }

    func finish(_ session: SessionID, of terminal: TerminalID, message: String?, at date: Date) {
        guard roster.finish(session, message: message, at: date) else { return }
        store.save(roster.workers)
        events.raise(WorkerEvent(.turnFinished, terminal: terminal))
    }

    func keep(sessions: Set<SessionID>) {
        if roster.keep(sessions: sessions) { store.save(roster.workers) }
    }
}
