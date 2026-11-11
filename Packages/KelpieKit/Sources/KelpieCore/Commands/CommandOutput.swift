/// What a command answers besides success, for the socket and the command-line tool to print.
public enum CommandOutput: Codable, Sendable, Equatable {
    case worker(WorkerSnapshot)
    case workers([WorkerSnapshot])
    case workerDetails(WorkerDetails)
    case workerQuestions([WorkerQuestion])
    case workflows([Workflow])
    case agents([AgentListing])
}
