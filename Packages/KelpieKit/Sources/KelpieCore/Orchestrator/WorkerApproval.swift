import Foundation

/// What the orchestrator asked the user to approve before a worker moves on. Only the user grants or refuses it.
public struct PendingApproval: Codable, Equatable, Sendable {
    public let summary: String
    public let raised: Date

    public init(summary: String, raised: Date) {
        self.summary = summary
        self.raised = raised
    }
}

public struct WorkerApprovalRequest: Equatable, Sendable {
    public let terminal: TerminalID
    public let summary: String

    public init(terminal: TerminalID, summary: String) {
        self.terminal = terminal
        self.summary = summary
    }

    public init(arguments: [String: String]) throws(CommandError) {
        let target = try WorkerTarget(arguments: arguments, allowing: "summary")
        let summary = arguments["summary"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !summary.isEmpty else { throw .invalidArguments("summary is required, such as what the user approves") }
        self.init(terminal: target.terminal, summary: summary)
    }
}

/// The user's answer to an approval, which wakes the orchestrator with the decision and the note.
public struct ApprovalDecision: Equatable, Sendable {
    public let terminal: TerminalID
    public let granted: Bool
    public let note: String?

    public init(terminal: TerminalID, granted: Bool, note: String?) {
        self.terminal = terminal
        self.granted = granted
        self.note = note
    }

    public init(arguments: [String: String], granted: Bool) throws(CommandError) {
        let target = try WorkerTarget(arguments: arguments, allowing: "note")
        let note = arguments["note"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(terminal: target.terminal, granted: granted, note: note?.isEmpty == false ? note : nil)
    }

    public var event: WorkerEvent {
        var details = ["decision": granted ? "granted" : "refused"]
        details["note"] = note
        return WorkerEvent(.approval, terminal: terminal, details: details)
    }
}
