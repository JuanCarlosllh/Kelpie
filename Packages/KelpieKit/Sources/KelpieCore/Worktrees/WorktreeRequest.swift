import Foundation

public struct WorktreeRequest: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case name(WorktreeName)
        case issue(String)
    }

    public let project: ProjectID?
    public let source: Source
    /// A local branch or `origin/NAME`. Nil starts at origin's default branch.
    public let base: String?
    /// Replaces the branch the source gives, while the folder still follows the source.
    public let branch: String?
    public private(set) var checkout = WorktreeCheckout.full

    public init(project: ProjectID?, source: Source, base: String? = nil, branch: String? = nil) {
        self.project = project
        self.source = source
        self.base = base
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
        let base = try rest.removeValue(forKey: "base").map(Self.base)
        let branch = try rest.removeValue(forKey: "branch").map(Self.branch)
        let checkout = try rest.removeValue(forKey: "sparse").map(WorktreeCheckout.init(sparse:)) ?? .full
        try rest.rejectUnknown()
        switch (typed, issue) {
        case (nil, nil): throw .invalidArguments("name or issue is required")
        case (.some, .some): throw .invalidArguments("give name or issue, not both")
        case let (typed?, nil): try self.init(project: project, source: .name(WorktreeName(typed)), base: base, branch: branch)
        case let (nil, issue?):
            let text = issue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw .invalidArguments("the issue is empty") }
            self.init(project: project, source: .issue(text), base: base, branch: branch)
        }
        self.checkout = checkout
    }

    private static func base(_ text: String) throws(CommandError) -> String {
        let base = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { throw .invalidArguments("the base is empty") }
        return base
    }

    private static func branch(_ typed: String) throws(CommandError) -> String {
        let branch = WorktreeName.branch(typed)
        guard !branch.isEmpty else { throw .invalidArguments("the branch is empty") }
        return branch
    }
}
