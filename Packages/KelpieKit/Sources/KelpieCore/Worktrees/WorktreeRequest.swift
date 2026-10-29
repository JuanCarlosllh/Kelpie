public struct WorktreeRequest: Equatable, Sendable {
    public let project: ProjectID?
    public let name: WorktreeName

    public init(project: ProjectID?, name: WorktreeName) {
        self.project = project
        self.name = name
    }

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        let project = try rest.takeID("project").map(ProjectID.init)
        guard let typed = rest.removeValue(forKey: "name") else { throw .invalidArguments("name is required") }
        try rest.rejectUnknown()
        try self.init(project: project, name: WorktreeName(typed))
    }
}
