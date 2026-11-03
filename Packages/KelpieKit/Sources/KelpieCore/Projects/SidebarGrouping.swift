import Foundation

public enum SidebarGrouping: String, CaseIterable, Codable, Sendable {
    case none, status, pullRequest, project

    public var title: String {
        switch self {
        case .none: "None"
        case .status: "Status"
        case .pullRequest: "Pull Request"
        case .project: "Project"
        }
    }

    public static func target(in arguments: [String: String]) throws(CommandError) -> SidebarGrouping {
        try mode(in: arguments)
    }

    /// Project grouping shows the project tree, so it has no groups of spaces.
    var groups: [SpaceGroup] {
        switch self {
        case .none, .project: [.all]
        case .status: AgentState.allCases.reversed().map(SpaceGroup.agents) + [.agents(nil)]
        case .pullRequest: PullRequestBucket.allCases.map(SpaceGroup.pullRequests) + [.pullRequests(nil)]
        }
    }

    func group(of facts: SpaceFacts) -> SpaceGroup {
        switch self {
        case .none, .project: .all
        case .status: .agents(facts.activity?.state)
        case .pullRequest: .pullRequests(facts.pullRequest.map(PullRequestBucket.init))
        }
    }
}

public enum PullRequestBucket: String, CaseIterable, Sendable {
    case needsWork, inReview, ready, draft, merged, closed

    /// Comments and an unknown tally both read as review, so a row does not hop groups when the tally expires.
    public init(_ status: PullRequestStatus) {
        self = switch status {
        case .conflicted, .checksFailing, .behind: .needsWork
        case .checksPending, .blocked, .botComments, .unresolvedComments: .inReview
        case .ready: .ready
        case .draft: .draft
        case .merged: .merged
        case .closed: .closed
        }
    }

    public var title: String {
        switch self {
        case .needsWork: "Needs Work"
        case .inReview: "In Review"
        case .ready: "Ready"
        case .draft: "Draft"
        case .merged: "Merged"
        case .closed: "Closed"
        }
    }
}

public enum SpaceGroup: Hashable, Sendable {
    case all
    case agents(AgentState?)
    case pullRequests(PullRequestBucket?)

    public var id: String {
        switch self {
        case .all: "all"
        case let .agents(state): "agents-\(state?.rawValue ?? "none")"
        case let .pullRequests(bucket): "pullRequests-\(bucket?.rawValue ?? "none")"
        }
    }

    public var title: String {
        switch self {
        case .all: "All"
        case .agents(.waiting): "Waiting"
        case .agents(.running): "Running"
        case .agents(.done): "Done"
        case .agents(.idle): "Idle"
        case .agents(nil): "No Agents"
        case let .pullRequests(bucket): bucket?.title ?? "No Pull Request"
        }
    }
}

/// What the sidebar knows about one space when it groups spaces instead of projects.
public struct SpaceFacts: Equatable, Sendable {
    public let space: Space
    public let project: ProjectID
    /// The name the row shows, which Name sorts by.
    public let title: String
    public let activity: SpaceActivity?
    public let pullRequest: PullRequestStatus?

    public init(space: Space, project: ProjectID, title: String, activity: SpaceActivity?, pullRequest: PullRequestStatus?) {
        self.space = space
        self.project = project
        self.title = title
        self.activity = activity
        self.pullRequest = pullRequest
    }
}

public struct ShownGroup: Equatable, Sendable {
    public let group: SpaceGroup
    public let spaces: [Space]

    public init(group: SpaceGroup, spaces: [Space]) {
        self.group = group
        self.spaces = spaces
    }
}

public extension ProjectOrder {
    /// `facts` come in the user order, which breaks every tie. Empty groups are left out.
    func arrange(_ facts: [SpaceFacts], by grouping: SidebarGrouping, pinned: Set<Space>) -> [ShownGroup] {
        let entries = facts.enumerated().map { index, facts in
            Entry(index: index, facts: facts, rank: Rank(facts.activity, isPinned: pinned.contains(facts.space)))
        }
        let shown = entries.filter { self != .activity || $0.rank != nil }.sorted(by: precedes)
        let grouped = Dictionary(grouping: shown) { grouping.group(of: $0.facts) }
        return grouping.groups.compactMap { group in
            grouped[group].map { ShownGroup(group: group, spaces: $0.map(\.facts.space)) }
        }
    }

    private func precedes(_ lhs: Entry, _ rhs: Entry) -> Bool {
        switch self {
        case .manual:
            lhs.index < rhs.index
        case .added:
            (rhs.facts.project, lhs.index) < (lhs.facts.project, rhs.index)
        case .name:
            Self.precedes(lhs.facts.title, rhs.facts.title, tie: lhs.index < rhs.index)
        case .activity:
            if let left = lhs.rank, let right = rhs.rank, left != right { left < right } else { lhs.index < rhs.index }
        }
    }
}

private struct Entry {
    let index: Int
    let facts: SpaceFacts
    let rank: Rank?
}
