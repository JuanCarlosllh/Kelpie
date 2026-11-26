/// A worker is named by its terminal, as the Control Panel, `agent.answer` and `kelpie text` name its agent.
public struct WorkerSnapshot: Codable, Sendable, Equatable {
    public let terminal: TerminalID
    public let project: String
    public let worktree: String
    public let branch: String
    /// Nil until the agent reports, and after it quits.
    public let agent: AgentState?
    public let since: String?
    public let workflow: String?
    public let step: String?
    public let lastMessageLine: String?
    public let approval: String?
    public let pullRequest: WorkerPullRequest?
    /// Every pull request of the worker's task, as `IssuePullRequests` finds them, and missing while it has none.
    public let pullRequests: [WorkerPullRequest]?
    /// True while the worker is stalled, and missing otherwise.
    public let stalled: Bool?
    /// The checkouts of other projects, or other worktrees, where the worker's agent edited files. Missing while it has none.
    public let companions: [WorkerCompanion]?

    public init(
        terminal: TerminalID, project: String, worktree: String, branch: String, agent: AgentState?, since: String? = nil,
        workflow: String? = nil, step: String? = nil, lastMessageLine: String? = nil, approval: String? = nil,
        pullRequest: WorkerPullRequest? = nil, pullRequests: [WorkerPullRequest] = [], stalled: Bool? = nil, companions: [WorkerCompanion] = [],
    ) {
        self.terminal = terminal
        self.project = project
        self.worktree = worktree
        self.branch = branch
        self.agent = agent
        self.since = since
        self.workflow = workflow
        self.step = step
        self.lastMessageLine = lastMessageLine
        self.approval = approval
        self.pullRequest = pullRequest
        self.pullRequests = pullRequests.isEmpty ? nil : pullRequests
        self.stalled = stalled == true ? true : nil
        self.companions = companions.isEmpty ? nil : companions
    }

    /// A snapshot made before the task's other pull requests were known still counts its branch's.
    public var everyPullRequest: [WorkerPullRequest] {
        pullRequests ?? pullRequest.map { [$0] } ?? []
    }

    /// A companion's pull request opens from the companion's space, where its branch finds it.
    public func space(of pullRequest: WorkerPullRequest) -> Space {
        let companion = pullRequest.project.flatMap { project in companions?.first { $0.project == project && $0.branch != nil } }
        return .worktree(companion?.folder ?? worktree)
    }
}

/// A checkout where a worker's agent edited files, as the sidebar shows it under the worker's worktree.
public struct WorkerCompanion: Codable, Sendable, Equatable {
    /// The project's name, or the folder's name for a checkout that no project holds.
    public let project: String
    public let folder: String
    /// Missing for a checkout outside every project and a detached one.
    public let branch: String?
    public let pullRequest: WorkerPullRequest?

    public init(project: String, folder: String, branch: String?, pullRequest: WorkerPullRequest?) {
        self.project = project
        self.folder = folder
        self.branch = branch
        self.pullRequest = pullRequest
    }
}

/// The pull request of the worker's branch as the sidebar last saw it, so the orchestrator knows when its work has landed.
public struct WorkerPullRequest: Codable, Sendable, Equatable {
    public static let merged = PullRequestState.merged.rawValue.lowercased()

    public let number: Int
    public let url: String
    /// open, merged or closed.
    public let state: String
    /// expected, error, failure, pending or success, and nil when the repository has no CI.
    public let checks: String?
    /// The companion's project for a pull request of a companion, since its number counts in another repository.
    public let project: String?

    public init(number: Int, url: String, state: String, checks: String?, project: String? = nil) {
        self.number = number
        self.url = url
        self.state = state
        self.checks = checks
        self.project = project
    }

    public init(_ pullRequest: PullRequest, project: String? = nil) {
        self.init(
            number: pullRequest.number,
            url: (pullRequest.webURL ?? pullRequest.url).absoluteString,
            state: pullRequest.state.rawValue.lowercased(),
            checks: pullRequest.checks?.rawValue.lowercased(),
            project: project,
        )
    }

    /// Two repositories may each have a pull request with the same number.
    public var key: String {
        project.map { "\($0)#\(number)" } ?? "#\(number)"
    }
}
