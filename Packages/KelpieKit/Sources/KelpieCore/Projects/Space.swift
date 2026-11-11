public enum Space: Hashable, Sendable {
    case orchestrator
    case scratchpad
    case project(ProjectID)
    case worktree(String)

    private static let scratchpadArgument = "scratchpad"
    private static let orchestratorArgument = "orchestrator"

    public init(argument: String) throws(CommandError) {
        if argument == Self.scratchpadArgument {
            self = .scratchpad
            return
        }
        if argument == Self.orchestratorArgument {
            self = .orchestrator
            return
        }
        if argument.hasPrefix("/") {
            self = .worktree(argument)
            return
        }
        guard let number = Int(argument), number > 0 else {
            throw .invalidArguments("space must be orchestrator, scratchpad, a project ID or a worktree path from kelpie state")
        }
        self = .project(ProjectID(rawValue: number))
    }

    public var projectID: ProjectID? {
        if case let .project(id) = self { id } else { nil }
    }

    public var worktreePath: String? {
        if case let .worktree(path) = self { path } else { nil }
    }

    public var argument: String {
        switch self {
        case .orchestrator: Self.orchestratorArgument
        case .scratchpad: Self.scratchpadArgument
        case let .project(id): String(id.rawValue)
        case let .worktree(path): path
        }
    }

    public static func target(in arguments: [String: String]) throws(CommandError) -> Space {
        try arguments.rejectUnknown(allowing: "space")
        guard let value = arguments["space"] else { throw .invalidArguments("space is required") }
        let space = try Space(argument: value)
        // Git reports real paths, so /tmp must match /private/tmp.
        guard case let .worktree(path) = space, let real = Folder.realPath(path) else { return space }
        return .worktree(real)
    }
}
