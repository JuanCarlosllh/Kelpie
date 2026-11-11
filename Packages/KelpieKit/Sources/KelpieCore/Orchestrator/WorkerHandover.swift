/// A worker that the user starts from the form, which the orchestrator takes over, with the same rules and cap as `worker.start`.
public struct WorkerHandover: Equatable, Sendable {
    public static let needsOrchestrator = "a workflow needs a running orchestrator, so open the Orchestrator first or start the worker without one"

    public let start: WorkerStartRequest

    public init(arguments: [String: String], orchestratorIsRunning: Bool) throws(CommandError) {
        let start = try WorkerStartRequest(arguments: arguments)
        if start.workflow != nil, !orchestratorIsRunning { throw .invalidArguments(Self.needsOrchestrator) }
        self.start = start
    }

    public func event(for terminal: TerminalID) -> WorkerEvent {
        WorkerEvent(.handover, terminal: terminal, details: start.workflow.map { ["workflow": $0] } ?? [:])
    }
}
