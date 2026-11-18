public enum CommandOutput: Codable, Sendable, Equatable {
    case worker(WorkerSnapshot)
    case workers([WorkerSnapshot])
    case workerDetails(WorkerDetails)
    case workerQuestions([WorkerQuestion])
    case activity([ActivityEntry])
    case workflows([Workflow])
    case agents([AgentListing])
    case projects([ProjectListing])
    case path(String)
    case paths([String])
    case createdWorktree(CreatedWorktree)
}
