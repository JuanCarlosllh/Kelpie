/// What an agent said at the end of its last reply, read from the end of its transcript, and the orchestrator's whole conversation.
public protocol TranscriptReading: Sendable {
    func lastMessage(of agentSession: String) async -> String?
    /// `unchanged` while the files still hold `size` bytes, so a poll costs no parse.
    func conversation(of agentSession: String, after size: UInt64?) async -> ConversationRead
}

public extension TranscriptReading {
    func conversation(of _: String, after _: UInt64?) async -> ConversationRead {
        .missing
    }
}

public enum ConversationRead: Equatable, Sendable {
    case read([ConversationEntry], size: UInt64, context: ContextUsage?)
    case unchanged
    case missing
}
