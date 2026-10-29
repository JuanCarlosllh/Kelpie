public struct ProjectID: RawRepresentable, Hashable, Codable, Sendable, Comparable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static func < (lhs: ProjectID, rhs: ProjectID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public extension ProjectID {
    static func target(in arguments: [String: String]) throws(CommandError) -> ProjectID? {
        try arguments.rejectUnknown(allowing: "project")
        guard let value = arguments["project"] else { return nil }
        guard let number = Int(value), number > 0 else {
            throw .invalidArguments("project must be a project ID from kelpie state")
        }
        return ProjectID(rawValue: number)
    }
}
