import Foundation

public struct WorktreeRequest: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case name(WorktreeName)
        case issue(String)
    }

    public let project: ProjectID?
    public let source: Source
    /// Replaces the branch the source gives, while the folder still follows the source.
    public let branch: String?

    public init(project: ProjectID?, source: Source, branch: String? = nil) {
        self.project = project
        self.source = source
        self.branch = branch
    }

    public init(project: ProjectID?, name: WorktreeName) {
        self.init(project: project, source: .name(name))
    }

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        let project = try rest.takeID("project").map(ProjectID.init)
        let typed = rest.removeValue(forKey: "name")
        let issue = rest.removeValue(forKey: "issue")
        let branch = try rest.removeValue(forKey: "branch").map(Self.branch)
        try rest.rejectUnknown()
        switch (typed, issue) {
        case (nil, nil): throw .invalidArguments("name or issue is required")
        case (.some, .some): throw .invalidArguments("give name or issue, not both")
        case let (typed?, nil): try self.init(project: project, source: .name(WorktreeName(typed)), branch: branch)
        case let (nil, issue?):
            let text = issue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw .invalidArguments("the issue is empty") }
            self.init(project: project, source: .issue(text), branch: branch)
        }
    }

    private static func branch(_ typed: String) throws(CommandError) -> String {
        let branch = WorktreeName.branch(typed)
        guard !branch.isEmpty else { throw .invalidArguments("the branch is empty") }
        return branch
    }
}
