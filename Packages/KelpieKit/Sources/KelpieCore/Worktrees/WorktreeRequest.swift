import Foundation

public struct WorktreeRequest: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case name(WorktreeName)
        case issue(String)
    }

    public let project: ProjectID?
    public let source: Source

    public init(project: ProjectID?, source: Source) {
        self.project = project
        self.source = source
    }

    public init(project: ProjectID?, name: WorktreeName) {
        self.init(project: project, source: .name(name))
    }

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        let project = try rest.takeID("project").map(ProjectID.init)
        let typed = rest.removeValue(forKey: "name")
        let issue = rest.removeValue(forKey: "issue")
        try rest.rejectUnknown()
        switch (typed, issue) {
        case (nil, nil): throw .invalidArguments("name or issue is required")
        case (.some, .some): throw .invalidArguments("give name or issue, not both")
        case let (typed?, nil): try self.init(project: project, source: .name(WorktreeName(typed)))
        case let (nil, issue?):
            let text = issue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw .invalidArguments("the issue is empty") }
            self.init(project: project, source: .issue(text))
        }
    }
}
