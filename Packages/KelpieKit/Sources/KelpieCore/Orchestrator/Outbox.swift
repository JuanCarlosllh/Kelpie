/// Messages the user sent that the orchestrator's transcript does not show yet, so the conversation shows them at once.
/// A message leaves when the transcript gains a user message or a `!` command, counted rather than matched, since a paste may read differently there.
public struct Outbox: Equatable, Sendable {
    public struct Message: Equatable, Sendable, Identifiable {
        public let id: Int
        public let text: String
        /// Sent while the orchestrator worked, so Claude Code holds it until the turn ends.
        public let isQueued: Bool
        let session: String
    }

    public private(set) var messages: [Message] = []
    private var session: String?
    private var shown = 0
    private var sent = 0

    public init() {}

    public mutating func send(_ text: String, queued: Bool, session: String) {
        sent += 1
        messages.append(Message(id: sent, text: text, isQueued: queued, session: session))
    }

    public mutating func confirm(by entries: [ConversationEntry], in session: String) {
        let users = entries.count { entry in
            switch entry.item {
            case .user, .shell: true
            default: false
            }
        }
        if session != self.session {
            messages.removeAll { $0.session != session }
            self.session = session
            shown = 0
        }
        messages.removeFirst(min(max(users - shown, 0), messages.count))
        shown = users
    }
}
