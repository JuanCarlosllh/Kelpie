public struct Worktree: Codable, Sendable, Equatable {
    public let path: String
    public let head: String
    public let branch: String?
    /// The branch a rebase in progress checks out again. Git lists the worktree as detached until it ends.
    public let rebasing: String?
    public let isPrunable: Bool
    public let isLocked: Bool
    /// The folders of a sparse checkout. Nil for a full checkout.
    public let sparseFolders: [String]?

    public init(
        path: String, head: String, branch: String?, rebasing: String? = nil, isPrunable: Bool, isLocked: Bool = false, sparseFolders: [String]? = nil,
    ) {
        self.path = path
        self.head = head
        self.branch = branch
        self.rebasing = rebasing
        self.isPrunable = isPrunable
        self.isLocked = isLocked
        self.sparseFolders = sparseFolders
    }

    public var isDetached: Bool {
        branch == nil && rebasing == nil
    }
}

public enum WorktreeList {
    private static let branchPrefix = "refs/heads/"

    /// Reads `git worktree list --porcelain -z`. Bare entries have no working tree, so they are skipped.
    public static func parse(_ output: String) -> [Worktree] {
        output.components(separatedBy: "\0\0").compactMap { record in
            var fields: [String: String] = [:]
            for field in record.split(separator: "\0") {
                let parts = field.split(separator: " ", maxSplits: 1)
                fields[String(parts[0])] = parts.count > 1 ? String(parts[1]) : ""
            }
            guard let path = fields["worktree"], fields["bare"] == nil else { return nil }
            let branch = fields["branch"].map { $0.hasPrefix(branchPrefix) ? String($0.dropFirst(branchPrefix.count)) : $0 }
            return Worktree(path: path, head: fields["HEAD"] ?? "", branch: branch, isPrunable: fields["prunable"] != nil, isLocked: fields["locked"] != nil)
        }
    }
}
