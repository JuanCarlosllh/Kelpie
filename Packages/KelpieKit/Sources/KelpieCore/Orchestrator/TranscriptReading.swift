/// What an agent said at the end of its last reply, read from the end of its transcript.
public protocol TranscriptReading: Sendable {
    func lastMessage(of agentSession: String) async -> String?
}
