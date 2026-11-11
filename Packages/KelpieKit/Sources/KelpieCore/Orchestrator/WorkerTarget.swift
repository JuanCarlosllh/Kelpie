/// The worker a show, send, interrupt or stop acts on, named by its terminal as `worker.list` names it.
public struct WorkerTarget: Equatable, Sendable {
    public let terminal: TerminalID

    public init(arguments: [String: String], allowing extra: String...) throws(CommandError) {
        if let unknown = arguments.keys.sorted().first(where: { $0 != "terminal" && !extra.contains($0) }) {
            throw .invalidArguments("unknown argument \(unknown)")
        }
        guard let value = arguments["terminal"], let number = Int(value), number > 0 else {
            throw .invalidArguments("terminal must be a worker's terminal ID from kelpie worker list")
        }
        terminal = TerminalID(rawValue: number)
    }
}

/// Kelpie records the name and enforces no order, as `docs/adr/0001` explains.
public struct WorkerStep: Equatable, Sendable {
    public let terminal: TerminalID
    public let name: String

    public init(terminal: TerminalID, name: String) {
        self.terminal = terminal
        self.name = name
    }

    public init(arguments: [String: String]) throws(CommandError) {
        let target = try WorkerTarget(arguments: arguments, allowing: "name")
        let name = arguments["name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { throw .invalidArguments("name is required, such as plan or review") }
        self.init(terminal: target.terminal, name: name)
    }
}

public extension WorkerRoster {
    /// The orchestrator sees every agent but acts only on the workers its role owns.
    func worker(holding session: SessionID?, terminal: TerminalID) throws(CommandError) -> OwnedWorker {
        guard let worker = workers.first(where: { $0.session == session }) else {
            throw .invalidArguments("terminal \(terminal.rawValue) is not a worker of the orchestrator, see kelpie worker list")
        }
        return worker
    }
}
