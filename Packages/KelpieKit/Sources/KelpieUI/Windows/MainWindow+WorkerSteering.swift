import Foundation
import KelpieCore

extension MainWindow {
    func workerDetails(_ target: WorkerTarget) throws -> WorkerDetails {
        let (worker, _) = try ownedWorker(target.terminal)
        guard let snapshot = snapshot(of: worker) else { throw TerminalError.unknown(target.terminal) }
        return WorkerDetails(worker: snapshot, status: agents.live[target.terminal], owned: worker, now: Date())
    }

    /// The host types the text and Return only into the idle or done state the app saw, and the agent then runs.
    func send(_ text: String, to target: WorkerTarget) async throws {
        let (_, session) = try ownedWorker(target.terminal)
        let status = agents.live[target.terminal]
        let steer = try AgentSteer.send(text, to: status, of: target.terminal)
        sessions.steer(session, steer)
        let after = await agentChange(of: target.terminal, from: status)
        guard after?.state == .running else { throw WorkerError.notTaken(target.terminal, after?.state) }
        Log.orchestrator.info("sent text to the worker in terminal \(target.terminal.rawValue, privacy: .public)")
    }

    /// Claude Code runs no Stop hook after an interrupt, so the host itself leaves the agent idle.
    func interrupt(_ target: WorkerTarget) async throws {
        let (_, session) = try ownedWorker(target.terminal)
        let status = agents.live[target.terminal]
        guard let steer = AgentSteer.interrupt(status) else { return }
        sessions.steer(session, steer)
        let after = await agentChange(of: target.terminal, from: status)
        if let state = after?.state, state == .running || state == .waiting { throw WorkerError.notTaken(target.terminal, state) }
    }

    /// The terminal and the worktree stay, and the login shell takes the tab when the agent ends.
    func stop(_ target: WorkerTarget) async throws {
        let (worker, session) = try ownedWorker(target.terminal)
        orchestration?.stopping.insert(worker.session)
        defer { orchestration?.stopping.remove(worker.session) }
        if let status = agents.live[target.terminal], let steer = AgentSteer.stop(status) {
            sessions.steer(session, steer)
            let after = await agentChange(of: target.terminal, from: status, timeout: .seconds(5)) { $0?.agentSession != status.agentSession }
            guard after?.agentSession != status.agentSession else { throw WorkerError.didNotEnd(target.terminal) }
        }
        orchestration?.remove(worker.session, of: target.terminal, as: .stopped)
        Log.orchestrator.info("stopped the worker in terminal \(target.terminal.rawValue, privacy: .public)")
        sync()
    }

    func noteWorkerTurn(_ current: AgentStatus?, after previous: AgentStatus?, of id: TerminalID) {
        guard let current, current.state == .done, previous?.state != .done, let orchestration, let session = workspace.session(of: id),
              orchestration.roster.workers.contains(where: { $0.session == session }) else { return }
        Task {
            let message = await orchestration.transcripts.lastMessage(of: current.agentSession)
            orchestration.finish(session, of: id, message: message, at: current.since)
        }
    }

    func ownedWorker(_ terminal: TerminalID) throws -> (OwnedWorker, SessionID) {
        guard let orchestration else { throw WorkerError.noOrchestrator }
        let session = workspace.session(of: terminal)
        let worker = try orchestration.roster.worker(holding: session, terminal: terminal)
        return (worker, worker.session)
    }

    /// The host answers a steer with a new status, so a status that stays the same means it dropped the steer.
    func agentChange(
        of id: TerminalID,
        from status: AgentStatus?,
        timeout: Duration = .seconds(2),
        until changed: (AgentStatus?) -> Bool = { _ in true },
    ) async -> AgentStatus? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            let now = agents.live[id]
            if now != status, changed(now) { return now }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return agents.live[id]
    }
}
