public struct Worktree: Codable, Sendable, Equatable {
    public let path: String
    public let head: String
    public let branch: String?
    public let isPrunable: Bool
    public let isLocked: Bool

    public init(path: String, head: String, branch: String?, isPrunable: Bool, isLocked: Bool = false) {
        self.path = path
        self.head = head
        self.branch = branch
        self.isPrunable = isPrunable
        self.isLocked = isLocked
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
