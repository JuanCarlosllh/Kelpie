import Foundation

/// Messages the user sent that the orchestrator's transcript does not show yet, so the conversation shows them at once.
/// A message leaves when the transcript holds a user message or a `!` command written after it was sent. A count drifts and a paste may read differently there.
public struct Outbox: Equatable, Sendable {
    public struct Message: Equatable, Sendable, Identifiable {
        public let id: Int
        public let text: String
        /// Sent while the orchestrator worked, so Claude Code holds it until the turn ends.
        public let isQueued: Bool
        let session: String
        let sent: Date
    }

    public private(set) var messages: [Message] = []
    private var session: String?
    private var sent = 0

    public init() {}

    public mutating func send(_ text: String, queued: Bool, session: String, at date: Date = Date()) {
        sent += 1
        messages.append(Message(id: sent, text: text, isQueued: queued, session: session, sent: date))
    }

    public mutating func confirm(by entries: [ConversationEntry], in session: String) {
        if session != self.session {
            messages.removeAll { $0.session != session }
            self.session = session
        }
        guard let latest = entries.compactMap(\.item.sentByUser).max() else { return }
        messages.removeAll { $0.sent <= latest }
    }
}

private extension ConversationItem {
    var sentByUser: Date? {
        switch self {
        case let .user(_, date), let .shell(_, output: _, date): date
        default: nil
        }
    }
}
