public struct ProjectMoveRequest: Equatable, Sendable {
    public let project: ProjectID?
    public let index: Int

    public init(project: ProjectID?, index: Int) {
        self.project = project
        self.index = index
    }

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "project", "index")
        var rest = arguments
        let project = try rest.takeID("project").map(ProjectID.init)
        guard let value = rest["index"] else { throw .invalidArguments("index is required") }
        guard let index = Int(value), index >= 0 else { throw .invalidArguments("index must be 0 or more") }
        self.init(project: project, index: index)
    }
}
