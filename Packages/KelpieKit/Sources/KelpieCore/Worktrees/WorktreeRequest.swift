import Foundation

public struct WorktreeRequest: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case name(WorktreeName)
        case issue(String)
        /// A local branch or `origin/NAME`, opened instead of created.
        case existing(String)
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
        let existing = rest.removeValue(forKey: "existing")
        let base = try rest.removeValue(forKey: "base").map(Self.base)
        let branch = try rest.removeValue(forKey: "branch").map(Self.branch)
        let checkout = try rest.removeValue(forKey: "sparse").map(WorktreeCheckout.init(sparse:)) ?? .full
        try rest.rejectUnknown()
        try Self.requireOne(of: ["name", "issue", "existing"], in: arguments)
        if let typed {
            try self.init(project: project, source: .name(WorktreeName(typed)), base: base, branch: branch)
        } else if let issue {
            let text = issue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw .invalidArguments("the issue is empty") }
            self.init(project: project, source: .issue(text), base: base, branch: branch)
        } else {
            let name = existing?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { throw .invalidArguments("the existing branch is empty") }
            guard base == nil else { throw .invalidArguments("base does not apply to an existing branch, which keeps its commits") }
            guard branch == nil else { throw .invalidArguments("branch does not apply to an existing branch, which keeps its name") }
            self.init(project: project, source: .existing(name))
        }
        self.checkout = checkout
    }

    /// `worker.start` takes fewer sources than `worktree.create`, so the caller names the ones it takes.
    public static func requireOne(of keys: [String], in arguments: [String: String]) throws(CommandError) {
        let listed = keys.dropLast().joined(separator: ", ")
        switch keys.count(where: { arguments[$0] != nil }) {
        case 0: throw .invalidArguments("\(listed) or \(keys.last ?? "") is required")
        case 1: return
        default: throw .invalidArguments("give only one of \(listed) and \(keys.last ?? "")")
        }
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
