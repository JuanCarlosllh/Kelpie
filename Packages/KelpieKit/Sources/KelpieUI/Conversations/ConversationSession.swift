import Foundation
import KelpieCore
import Observation

enum ConversationState: Equatable {
    case notStarted
    case loading
    case items([ConversationEntry])
    case unreadable
}

/// One conversation the window draws: the orchestrator's, or that of a terminal where Claude Code runs. Each keeps its own draft.
@MainActor
@Observable
final class ConversationSession {
    enum Owner: Equatable {
        case orchestrator
        case terminal(TerminalID)
    }

    let owner: Owner
    var state = ConversationState.notStarted
    var draft = ""
    var images: [DraftImage] = []
    var outbox = Outbox()
    var failure: String?
    var context: ContextUsage?
    var agent: AgentState?
    var since: Date?
    /// What the hooks report, which the sidebar shows too, so the tray never disagrees with it.
    var subagents: [Subagent] = []
    /// The place that shows the conversation decides who asks.
    var waiting: Waiting?
    /// Raised when the conversation should take the keys, such as when its tab gets the focus.
    var focusRequest = 0

    init(owner: Owner) {
        self.owner = owner
    }

    var isOrchestrator: Bool {
        owner == .orchestrator
    }

    var terminal: TerminalID? {
        if case let .terminal(id) = owner { return id }
        return nil
    }

    /// Nil while the view shows a message instead of a list.
    var items: [ConversationEntry]? {
        if case let .items(items) = state { return items }
        return nil
    }

    func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<ConversationSession, Value>, to value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    func follow(_ status: AgentStatus?, terminal: TerminalID?) {
        set(\.agent, to: status?.state)
        set(\.since, to: status?.since)
        set(\.subagents, to: status?.detail.subagents ?? [])
        set(\.waiting, to: terminal.flatMap { id in status?.waitingOn.map { Waiting(terminal: id, detail: $0) } })
    }

    struct Waiting: Equatable {
        let terminal: TerminalID
        let detail: AgentDetail
    }
}

/// Where a conversation shows, which decides its words and where Open Terminal goes.
enum ConversationPlace: Equatable {
    case orchestrator, tab, preview

    /// Who the conversation talks to, as the input and the thinking line name it.
    var speaker: String {
        self == .orchestrator ? "the orchestrator" : "Claude Code"
    }

    /// The speaker at the start of a sentence.
    var speakerTitle: String {
        self == .orchestrator ? "The orchestrator" : "Claude Code"
    }

    /// The speaker as a label names it, such as the header of each of its turns.
    var speakerName: String {
        self == .orchestrator ? "Orchestrator" : "Claude Code"
    }

    var shell: String {
        self == .orchestrator ? "the orchestrator's shell" : "this terminal's shell"
    }
}
