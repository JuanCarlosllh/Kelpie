import Foundation

/// One agent on the Control Panel board.
public struct BoardCard: Equatable, Sendable, Identifiable {
    public let terminal: TerminalID
    public let space: Space
    public let project: ProjectID?
    public let projectName: String
    public let title: String
    public let branch: String?
    public let issue: String?
    public let state: AgentState
    public let since: Date
    public let detail: AgentDetail
    public let model: String?
    public let tokens: Int?

    public var id: TerminalID {
        terminal
    }

    /// A done or idle agent waits for a prompt, so the board offers to close its tab.
    public var isBetweenTurns: Bool {
        state == .done || state == .idle
    }

    public init(
        terminal: TerminalID,
        space: Space,
        project: ProjectID?,
        projectName: String,
        title: String,
        branch: String? = nil,
        issue: String? = nil,
        state: AgentState,
        since: Date,
        detail: AgentDetail = AgentDetail(),
        model: String? = nil,
        tokens: Int? = nil,
    ) {
        self.terminal = terminal
        self.space = space
        self.project = project
        self.projectName = projectName
        self.title = title
        self.branch = branch
        self.issue = issue
        self.state = state
        self.since = since
        self.detail = detail
        self.model = model
        self.tokens = tokens
    }
}

public struct BoardFilter: Equatable, Sendable {
    public var query: String
    public var hidden: Set<ProjectID>

    public init(query: String = "", hidden: Set<ProjectID> = []) {
        self.query = query
        self.hidden = hidden
    }

    /// The Scratchpad belongs to no project, so only the query hides its agents.
    public func shows(_ card: BoardCard) -> Bool {
        if let project = card.project, hidden.contains(project) { return false }
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return true }
        return [card.title, card.branch, card.projectName, card.issue].compactMap(\.self).contains { $0.localizedStandardContains(words) }
    }
}

public enum BoardLanes: String, Codable, Sendable, CaseIterable {
    case none, project
}

public struct BoardColumn: Equatable, Sendable {
    public let state: AgentState
    public let cards: [BoardCard]
}

public struct BoardLane: Equatable, Sendable, Identifiable {
    /// Nil for the single lane without swimlanes, and for the Scratchpad lane.
    public let project: ProjectID?
    public let name: String
    public let columns: [BoardColumn]
    public var isOrchestrator = false

    public var id: String {
        if isOrchestrator { return "orchestrator" }
        return project.map { "project-\($0.rawValue)" } ?? (name.isEmpty ? "all" : "scratchpad")
    }

    public var count: Int {
        columns.reduce(0) { $0 + $1.cards.count }
    }
}

public enum AgentBoard {
    /// The column order of the board, most urgent first.
    public static let states: [AgentState] = [.waiting, .running, .done, .idle]

    /// Lanes follow the order of the cards, and a lane without a shown card is left out.
    public static func lanes(of cards: [BoardCard], filter: BoardFilter, by lanes: BoardLanes) -> [BoardLane] {
        let shown = cards.filter(filter.shows)
        guard lanes == .project else { return [lane(project: nil, name: "", cards: shown)] }
        let orchestrator = shown.filter { $0.space == .orchestrator }
        let others = shown.filter { $0.space != .orchestrator }
        var order: [ProjectID?] = []
        for card in others where !order.contains(card.project) {
            order.append(card.project)
        }
        let projects = order.map { project in
            let members = others.filter { $0.project == project }
            return lane(project: project, name: members.first?.projectName ?? "", cards: members)
        }
        guard !orchestrator.isEmpty else { return projects }
        var first = lane(project: nil, name: "Orchestrator", cards: orchestrator)
        first.isOrchestrator = true
        return [first] + projects
    }

    public static func counts(of lanes: [BoardLane]) -> [AgentState: Int] {
        lanes.flatMap(\.columns).reduce(into: [:]) { counts, column in counts[column.state, default: 0] += column.cards.count }
    }

    /// Such as "2 need you · 4 working · 1 done · 1 idle", without the waiting part when nobody waits.
    public static func summary(of counts: [AgentState: Int]) -> String {
        let waiting = counts[.waiting] ?? 0
        let rest = ["\(counts[.running] ?? 0) working", "\(counts[.done] ?? 0) done", "\(counts[.idle] ?? 0) idle"]
        return ((waiting > 0 ? ["\(waiting) \(waiting == 1 ? "needs" : "need") you"] : []) + rest).joined(separator: " · ")
    }

    /// The longest wait comes first, and in the other columns the latest change.
    private static func lane(project: ProjectID?, name: String, cards: [BoardCard]) -> BoardLane {
        let columns = states.map { state in
            let members = cards.filter { $0.state == state }.sorted { first, second in
                guard first.since != second.since else { return first.terminal < second.terminal }
                return state == .waiting ? first.since < second.since : first.since > second.since
            }
            return BoardColumn(state: state, cards: members)
        }
        return BoardLane(project: project, name: name, columns: columns)
    }
}

public enum BoardStep: Sendable {
    case up, down, left, right
}

public extension AgentBoard {
    /// Up and Down walk the cards column by column, and Left and Right keep the row in the next column that has cards.
    static func step(_ step: BoardStep, from current: TerminalID?, in lanes: [BoardLane]) -> TerminalID? {
        let columns = lanes.flatMap(\.columns).filter { !$0.cards.isEmpty }.map { $0.cards.map(\.terminal) }
        let flat = columns.flatMap(\.self)
        guard let current, let column = columns.firstIndex(where: { $0.contains(current) }),
              let row = columns[column].firstIndex(of: current), let index = flat.firstIndex(of: current)
        else { return flat.first }
        switch step {
        case .up: return flat[max(index - 1, 0)]
        case .down: return flat[min(index + 1, flat.count - 1)]
        case .left, .right:
            let next = min(max(column + (step == .left ? -1 : 1), 0), columns.count - 1)
            return columns[next][min(row, columns[next].count - 1)]
        }
    }
}

public extension AgentStatus {
    /// Background subagents run on after the turn ends, so the board files their agent as working.
    var boardState: AgentState {
        guard state == .done || state == .idle, detail.subagents.contains(where: \.isRunning) else { return state }
        return .running
    }

    /// A new tool or prompt in the same state, which the board shows and nothing else needs. The sidebar shows subagents too.
    func differsOnlyInDetail(from other: AgentStatus) -> Bool {
        self != other && kind == other.kind && state == other.state && since == other.since && processID == other.processID
            && agentSession == other.agentSession && folder == other.folder && options == other.options
            && detail.subagents == other.detail.subagents && waitingOn?.asks(as: other.waitingOn) != false
    }

    /// What the agent asks the user, which only a waiting agent does.
    var waitingOn: AgentDetail? {
        state == .waiting ? detail : nil
    }
}

public extension AgentBoard {
    /// Seconds count while an agent waits, so the time in state reads "42s", "7m" or "1h 5m".
    static func age(from since: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(since)))
        return switch seconds {
        case ..<60: "\(seconds)s"
        case ..<3600: "\(seconds / 60)m"
        case ..<86400: "\(seconds / 3600)h \(seconds % 3600 / 60)m"
        default: "\(seconds / 86400)d"
        }
    }
}

private extension AgentDetail {
    func asks(as other: AgentDetail?) -> Bool {
        question == other?.question && choices == other?.choices
    }
}
