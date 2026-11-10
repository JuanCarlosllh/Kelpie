import Foundation
import KelpieCore

/// The orchestrator's folder and the workers its role owns. Every change to the roster is saved at once.
@MainActor
final class Orchestration {
    let folder: any OrchestratorPreparing
    let transcripts: any TranscriptReading
    private let store: any WorkerStoring
    private(set) var roster: WorkerRoster

    init(folder: any OrchestratorPreparing, store: any WorkerStoring, transcripts: any TranscriptReading) {
        self.folder = folder
        self.store = store
        self.transcripts = transcripts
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

    func remove(_ session: SessionID) {
        if roster.remove(session) { store.save(roster.workers) }
    }

    func finish(_ session: SessionID, message: String?, at date: Date) {
        if roster.finish(session, message: message, at: date) { store.save(roster.workers) }
    }

    func keep(sessions: Set<SessionID>) {
        if roster.keep(sessions: sessions) { store.save(roster.workers) }
    }
}
