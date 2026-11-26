import Foundation

public struct AgentKind: RawRepresentable, Codable, Hashable, Sendable {
    public static let claude = AgentKind(rawValue: "claude")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// Ordered by urgency, so `max()` gives the state a summary shows.
public enum AgentState: String, Codable, Sendable, CaseIterable, Comparable {
    case idle, done, running, waiting

    public static func < (lhs: AgentState, rhs: AgentState) -> Bool {
        allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
    }
}

/// `working` never ends a wait, and `settled` only ends a turn that is still running.
/// `background` is a subagent's work, which keeps the state and only ends a wait whose own tool goes on.
public enum AgentChange: String, Codable, Sendable {
    case idle, running, working, waiting, settled, done, ended, background
}

public struct AgentReport: Codable, Equatable, Sendable {
    public let kind: AgentKind
    public let agentSession: String
    public let processID: Int32
    public let change: AgentChange
    /// Where the agent started, so a resume works in the same project.
    public let folder: String?
    /// The flags to repeat on resume. Nil when the agent cannot be resumed.
    public let options: [String]?
    public let detail: AgentDetail?
    /// The tool call that a tool event is about, as the agent numbers its tool calls.
    public let toolUse: String?
    public let subagent: SubagentChange?
    /// The text that ended the turn, as the agent hands it to its stop hook.
    public let lastMessage: String?
    /// The absolute path of a file that a finished tool call changed.
    public let edited: String?

    public init(
        kind: AgentKind,
        agentSession: String,
        processID: Int32,
        change: AgentChange,
        folder: String? = nil,
        options: [String]? = nil,
        detail: AgentDetail? = nil,
        toolUse: String? = nil,
        subagent: SubagentChange? = nil,
        lastMessage: String? = nil,
        edited: String? = nil,
    ) {
        self.kind = kind
        self.agentSession = agentSession
        self.processID = processID
        self.change = change
        self.folder = folder
        self.options = options
        self.detail = detail
        self.toolUse = toolUse
        self.subagent = subagent
        self.lastMessage = lastMessage
        self.edited = edited
    }
}

public struct AgentStatus: Codable, Equatable, Sendable {
    /// Far below a session frame's payload, which carries the whole status.
    public static let lastMessageLimit = 32000

    public let kind: AgentKind
    public let state: AgentState
    public let since: Date
    public let processID: Int32
    public let agentSession: String
    public let folder: String?
    public let options: [String]?
    public let detail: AgentDetail
    public let started: Date?
    /// The text that ended the last turn, kept while the agent is done.
    public let lastMessage: String?

    public init(
        kind: AgentKind,
        state: AgentState,
        since: Date,
        processID: Int32,
        agentSession: String,
        folder: String? = nil,
        options: [String]? = nil,
        detail: AgentDetail = AgentDetail(),
        started: Date? = nil,
        lastMessage: String? = nil,
    ) {
        self.kind = kind
        self.state = state
        self.since = since
        self.processID = processID
        self.agentSession = agentSession
        self.folder = folder
        self.options = options
        self.detail = detail
        self.started = started
        self.lastMessage = lastMessage.map { $0.count <= Self.lastMessageLimit ? $0 : String($0.prefix(Self.lastMessageLimit)) }
    }

    /// A host of an older build sends no detail, so it decodes as empty.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(AgentKind.self, forKey: .kind)
        state = try container.decode(AgentState.self, forKey: .state)
        since = try container.decode(Date.self, forKey: .since)
        processID = try container.decode(Int32.self, forKey: .processID)
        agentSession = try container.decode(String.self, forKey: .agentSession)
        folder = try container.decodeIfPresent(String.self, forKey: .folder)
        options = try container.decodeIfPresent([String].self, forKey: .options)
        detail = try container.decodeIfPresent(AgentDetail.self, forKey: .detail) ?? AgentDetail()
        started = try container.decodeIfPresent(Date.self, forKey: .started)
        lastMessage = try container.decodeIfPresent(String.self, forKey: .lastMessage)
    }
}

public extension AgentStatus {
    static func after(_ report: AgentReport, current: AgentStatus?, now: Date) -> AgentStatus? {
        if let current, current.processID != report.processID { return current }
        let state: AgentState? = switch report.change {
        case .ended: nil
        case .working: current?.state == .waiting && !Self.ends(current, by: report) ? .waiting : .running
        case .settled: current?.state == .running ? .done : current?.state
        case .background: current?.state == .waiting && Self.ends(current, by: report) ? .running : current?.state
        case .idle, .running, .waiting, .done: AgentState(rawValue: report.change.rawValue)
        }
        guard let state else { return report.change == .ended && current?.agentSession == report.agentSession ? nil : current }
        let same = current?.agentSession == report.agentSession ? current : nil
        let known = same?.detail ?? AgentDetail()
        let detail = (report.detail?.merged(into: known, now: now) ?? known).applying(report.subagent).editing(report.edited).kept(in: state)
        let lastMessage = state == .done ? report.lastMessage ?? same?.lastMessage : nil
        if let same, same.state == state, same.detail == detail, same.lastMessage == lastMessage { return same }
        return AgentStatus(
            kind: report.kind,
            state: state,
            since: same?.state == state ? same?.since ?? now : now,
            processID: report.processID,
            agentSession: report.agentSession,
            folder: same?.state == state ? same?.folder : report.folder,
            options: same?.state == state ? same?.options : report.options,
            detail: detail,
            started: same == nil || report.change == .idle ? now : same?.started,
            lastMessage: lastMessage,
        )
    }

    /// The tool that asked only goes on once its dialog was answered, however the user answered it.
    private static func ends(_ current: AgentStatus?, by report: AgentReport) -> Bool {
        guard let asking = current?.detail.asking else { return false }
        return report.toolUse == asking
    }

    /// Escape or Ctrl-C interrupts a turn or cancels a dialog, and Return or a typed key answers a dialog.
    func afterInput(_ bytes: [UInt8], now: Date) -> AgentStatus {
        let next: AgentState? = switch (AgentKey(bytes), state) {
        case (.interrupt, .running), (.interrupt, .waiting): .idle
        case (.answer, .waiting): .running
        default: nil
        }
        guard let next else { return self }
        return AgentStatus(
            kind: kind,
            state: next,
            since: now,
            processID: processID,
            agentSession: agentSession,
            folder: folder,
            options: options,
            detail: detail.kept(in: next),
            started: started,
        )
    }
}

/// What one hook run gives the report mode.
public struct AgentHook: Sendable {
    /// The words after the kind on the hook command line.
    public let arguments: [String]
    public let input: Data
    public let environment: [String: String]
    /// The argv of the agent process, nil when it could not be read.
    public let agentArguments: [String]?

    public init(arguments: [String], input: Data, environment: [String: String], agentArguments: [String]?) {
        self.arguments = arguments
        self.input = input
        self.environment = environment
        self.agentArguments = agentArguments
    }
}

/// One agent behind Kelpie's generic status pipeline: how a terminal installs it, and how its raw events read.
public protocol AgentIntegration: Sendable {
    var kind: AgentKind { get }
    func environment(resources: String, inherited: [String: String]) -> [String: String]
    func report(_ hook: AgentHook) -> AgentReport?
    /// The shell command that resumes a saved agent, with a first prompt when given, or nil when it cannot be resumed safely.
    func resumeCommand(_ agent: SavedAgent, prompt: String?) -> String?
    /// The keys that pick `option` of the shown choices, or nil when the dialog cannot be answered by keys.
    func reply(to choices: AgentChoices, option: Int) -> AgentReply?
}

public extension AgentIntegration {
    func resumeCommand(_ agent: SavedAgent) -> String? {
        resumeCommand(agent, prompt: nil)
    }
}
