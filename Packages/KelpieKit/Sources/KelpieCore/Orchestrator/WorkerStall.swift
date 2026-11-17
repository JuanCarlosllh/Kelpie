import Foundation

/// A stalled worker, as `GLOSSARY.md` defines it: its turn ended, and the orchestrator has not moved it on since.
public enum WorkerStall {
    /// How long the orchestrator may sit without running before a worker it left counts as stalled.
    public static let patience: TimeInterval = 300

    /// When the worker stalled, or nil while it has not. A busy orchestrator may still get to it,
    /// so the clock starts at the later of the turn's end and the moment the orchestrator stopped running.
    public static func since(
        worker: AgentStatus?, activity: [ActivityEntry], approval: PendingApproval?, orchestrator: AgentStatus?, now: Date,
    ) -> Date? {
        guard let worker, worker.state == .done, approval == nil, orchestrator?.state != .running else { return nil }
        let ended = worker.since
        guard !activity.contains(where: { $0.actor == .orchestrator && $0.time >= ended }) else { return nil }
        let stalled = max(ended, orchestrator?.since ?? ended).addingTimeInterval(patience)
        return now >= stalled ? stalled : nil
    }

    /// What the Nudge button sends the orchestrator, through the conversation, as the user's message.
    public static func nudge(worker: String, terminal: TerminalID, ended: Date, now: Date) -> String {
        "\(worker) in terminal \(terminal.rawValue) finished its turn \(AgentBoard.age(from: ended, to: now)) ago, and nothing moved it on. "
            + "Read its last message with kelpie worker show \(terminal.rawValue), then send its next step, raise an approval for what needs "
            + "my consent, or record a step such as awaiting merge if it should wait."
    }
}
