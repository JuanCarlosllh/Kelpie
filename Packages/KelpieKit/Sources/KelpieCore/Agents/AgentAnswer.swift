import Foundation

/// The keys that pick one option in the agent's dialog, and the state the agent is in once they arrive.
public struct AgentReply: Equatable, Sendable {
    public let keys: [UInt8]
    public let next: AgentState

    public init(keys: [UInt8], next: AgentState) {
        self.keys = keys
        self.next = next
    }
}

/// An answer for the wait that began at `since`. The host types it only while that wait is still open.
public struct AgentAnswer: Codable, Equatable, Sendable {
    public let agentSession: String
    public let since: Date
    public let keys: [UInt8]
    public let next: AgentState

    public init(agentSession: String, since: Date, reply: AgentReply) {
        self.agentSession = agentSession
        self.since = since
        keys = reply.keys
        next = reply.next
    }
}

public extension AgentStatus {
    /// The wire keeps `since` to the microsecond, so the same wait matches within a millisecond.
    func after(_ answer: AgentAnswer, now: Date) -> AgentStatus? {
        guard state == .waiting, agentSession == answer.agentSession, abs(since.timeIntervalSince(answer.since)) < 0.001,
              answer.next == .running || answer.next == .idle, !answer.keys.isEmpty
        else { return nil }
        return AgentStatus(
            kind: kind,
            state: answer.next,
            since: now,
            processID: processID,
            agentSession: agentSession,
            folder: folder,
            options: options,
            detail: detail.kept(in: answer.next),
            started: started,
        )
    }
}

/// `option` counts from 1, as the board and the agent's dialog number the options.
public struct AgentAnswerRequest: Equatable, Sendable {
    public let terminal: TerminalID
    public let option: Int

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "terminal", "option")
        guard let value = arguments["terminal"], let number = Int(value), number > 0 else {
            throw .invalidArguments("terminal must be a terminal ID from kelpie state")
        }
        guard let text = arguments["option"], let option = Int(text), (1 ... AgentChoices.limit).contains(option) else {
            throw .invalidArguments("option must be the number of an option the agent shows, from 1 to \(AgentChoices.limit)")
        }
        terminal = TerminalID(rawValue: number)
        self.option = option
    }
}
