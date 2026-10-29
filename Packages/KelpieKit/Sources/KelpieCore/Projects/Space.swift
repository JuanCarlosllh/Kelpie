public enum Space: Hashable, Sendable {
    case scratchpad
    case project(ProjectID)

    private static let scratchpadArgument = "scratchpad"

    public init(argument: String) throws(CommandError) {
        if argument == Self.scratchpadArgument {
            self = .scratchpad
            return
        }
        guard let number = Int(argument), number > 0 else {
            throw .invalidArguments("space must be scratchpad or a project ID from kelpie state")
        }
        self = .project(ProjectID(rawValue: number))
    }

    public var projectID: ProjectID? {
        if case let .project(id) = self { id } else { nil }
    }

    public var argument: String {
        switch self {
        case .scratchpad: Self.scratchpadArgument
        case let .project(id): String(id.rawValue)
        }
    }

    public static func target(in arguments: [String: String]) throws(CommandError) -> Space {
        try arguments.rejectUnknown(allowing: "space")
        guard let value = arguments["space"] else { throw .invalidArguments("space is required") }
        return try Space(argument: value)
    }
}
