import Foundation

/// What `worker.show` answers. Times are ISO 8601 text, since the orchestrator reads them, not the app.
public struct WorkerDetails: Codable, Sendable, Equatable {
    public let terminal: TerminalID
    public let project: String
    public let worktree: String
    public let branch: String
    public let agent: AgentState?
    public let since: String?
    public let seconds: Int?
    public let lastMessage: String?
    public let finished: String?
    public let workflow: String?
    public let step: String?
    public let approval: String?
    public let pullRequest: WorkerPullRequest?
    public let pullRequests: [WorkerPullRequest]?
    public let stalled: Bool?

    public init(worker: WorkerSnapshot, status: AgentStatus?, owned: OwnedWorker, now: Date) {
        terminal = worker.terminal
        project = worker.project
        worktree = worker.worktree
        branch = worker.branch
        agent = status?.state
        since = status.map { Self.text($0.since) }
        seconds = status.map { max(0, Int(now.timeIntervalSince($0.since))) }
        lastMessage = owned.lastMessage
        finished = owned.finished.map(Self.text)
        workflow = owned.workflow
        step = owned.step
        approval = owned.approval?.summary
        pullRequest = worker.pullRequest
        pullRequests = worker.pullRequests
        stalled = worker.stalled
    }

    private static func text(_ date: Date) -> String {
        date.formatted(.iso8601)
    }
}
