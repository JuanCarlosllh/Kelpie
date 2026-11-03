import Foundation

public enum ProjectOrder: String, CaseIterable, Codable, Sendable {
    case manual, activity, added, name

    public var title: String {
        switch self {
        case .manual: "Manual"
        case .activity: "Agent Activity"
        case .added: "Date Added"
        case .name: "Name"
        }
    }

    public static func target(in arguments: [String: String]) throws(CommandError) -> ProjectOrder {
        try mode(in: arguments)
    }

    /// Sorting never rewrites the user order, so switching back to Manual restores it.
    public func arrange(
        _ projects: [Project],
        spaces: (ProjectID) -> [Space],
        activity: [Space: SpaceActivity],
        pinned: Set<Space>,
    ) -> [ShownProject] {
        switch self {
        case .manual: projects.map { ShownProject(project: $0, spaces: nil) }
        case .added: projects.sorted { $0.id > $1.id }.map { ShownProject(project: $0, spaces: nil) }
        case .name: projects.sorted(by: Self.byName).map { ShownProject(project: $0, spaces: nil) }
        case .activity: Self.byActivity(projects, spaces: spaces, activity: activity, pinned: pinned)
        }
    }

    private static func byName(_ lhs: Project, _ rhs: Project) -> Bool {
        precedes(lhs.name, rhs.name, tie: lhs.id < rhs.id)
    }

    /// Finder's order, so `app2` comes before `app10`.
    static func precedes(_ lhs: String, _ rhs: String, tie: @autoclosure () -> Bool) -> Bool {
        switch lhs.localizedStandardCompare(rhs) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: tie()
        }
    }

    private static func byActivity(
        _ projects: [Project],
        spaces: (ProjectID) -> [Space],
        activity: [Space: SpaceActivity],
        pinned: Set<Space>,
    ) -> [ShownProject] {
        let ranked = projects.compactMap { project -> (rank: Rank, shown: ShownProject)? in
            let shown = spaces(project.id).enumerated()
                .compactMap { index, space in Rank(activity[space], isPinned: pinned.contains(space)).map { (rank: $0, index: index, space: space) } }
                .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            guard let best = shown.first else { return nil }
            return (best.rank, ShownProject(project: project, spaces: shown.map(\.space)))
        }
        return ranked.sorted { ($0.rank, $0.shown.project.id) < ($1.rank, $1.shown.project.id) }.map(\.shown)
    }
}

/// The agents of one space, as the activity order and the Status grouping see them.
public struct SpaceActivity: Equatable, Sendable {
    /// The most urgent state of the space's agents.
    public let state: AgentState
    public let latest: Date

    public var isWaiting: Bool {
        state == .waiting
    }

    public init(state: AgentState, latest: Date) {
        self.state = state
        self.latest = latest
    }
}

public struct ShownProject: Equatable, Sendable {
    public let project: Project
    /// Nil shows every space of the project in its usual order.
    public let spaces: [Space]?

    public init(project: Project, spaces: [Space]?) {
        self.project = project
        self.spaces = spaces
    }
}

struct Rank: Comparable {
    enum Tier: Comparable {
        case waiting, agents, pinned
    }

    let tier: Tier
    let latest: Date

    init?(_ activity: SpaceActivity?, isPinned: Bool) {
        if let activity {
            tier = activity.isWaiting ? .waiting : .agents
            latest = activity.latest
        } else if isPinned {
            tier = .pinned
            latest = .distantPast
        } else {
            return nil
        }
    }

    static func < (lhs: Rank, rhs: Rank) -> Bool {
        (lhs.tier, rhs.latest) < (rhs.tier, lhs.latest)
    }
}

extension RawRepresentable where Self: CaseIterable, RawValue == String {
    static func mode(in arguments: [String: String]) throws(CommandError) -> Self {
        try arguments.rejectUnknown(allowing: "mode")
        guard let value = arguments["mode"] else { throw .invalidArguments("mode is required") }
        guard let mode = Self(rawValue: value) else {
            throw .invalidArguments("mode must be one of \(allCases.map(\.rawValue).joined(separator: ", "))")
        }
        return mode
    }
}
