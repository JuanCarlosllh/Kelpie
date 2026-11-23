import Foundation

/// What a tab that runs Claude Code shows: its conversation, drawn from its transcript, or its terminal.
public enum TabMode: String, Codable, CaseIterable, Sendable {
    case conversation, terminal
}

/// The tabs whose user chose their conversation. The choice outlives Claude Code, so the conversation returns when it starts again.
public struct TabModes: Equatable, Sendable {
    private var conversations: Set<TerminalID>

    public init(saved: [SavedTerminal] = []) {
        conversations = Set(saved.filter { $0.view == .conversation }.map(\.id))
    }

    public func choice(of terminal: TerminalID) -> TabMode {
        conversations.contains(terminal) ? .conversation : .terminal
    }

    public mutating func choose(_ mode: TabMode, for terminal: TerminalID) {
        switch mode {
        case .conversation: conversations.insert(terminal)
        case .terminal: conversations.remove(terminal)
        }
    }

    public mutating func forget(_ terminal: TerminalID) {
        conversations.remove(terminal)
    }

    public func shows(_ terminal: TerminalID, agent: AgentStatus?) -> TabMode {
        guard Self.hasConversation(agent) else { return .terminal }
        return choice(of: terminal)
    }

    /// Only Claude Code writes a transcript that Kelpie reads, and only once its session started.
    public static func hasConversation(_ agent: AgentStatus?) -> Bool {
        guard let agent else { return false }
        return agent.kind == .claude && !agent.agentSession.isEmpty
    }
}
