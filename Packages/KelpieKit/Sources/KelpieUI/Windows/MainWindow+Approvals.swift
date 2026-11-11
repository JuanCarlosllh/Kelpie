import KelpieCore

extension MainWindow {
    func askApproval(_ request: WorkerApprovalRequest) throws {
        let (_, session) = try ownedWorker(request.terminal)
        try orchestration?.ask(session, of: request.terminal, summary: request.summary)
        Log.orchestrator.info("the worker in terminal \(request.terminal.rawValue, privacy: .public) waits for an approval")
    }

    /// Only the dashboard and the main socket reach this, never the orchestrator's socket.
    func decide(_ decision: ApprovalDecision) throws {
        let (_, session) = try ownedWorker(decision.terminal)
        try orchestration?.decide(session, decision)
        let verb = decision.granted ? "granted" : "refused"
        Log.orchestrator.info("the user \(verb, privacy: .public) the approval of terminal \(decision.terminal.rawValue, privacy: .public)")
    }

    /// For the waiting badge: approvals of workers whose terminal is still there.
    var pendingApprovals: Int {
        orchestration?.roster.workers.count { $0.approval != nil && workspace.terminal(holding: $0.session) != nil } ?? 0
    }
}
