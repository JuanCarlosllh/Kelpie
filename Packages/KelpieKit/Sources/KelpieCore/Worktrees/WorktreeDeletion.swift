public struct DeletedBranch: Sendable, Equatable {
    public let name: String
    public let isMerged: Bool

    public init(name: String, isMerged: Bool) {
        self.name = name
        self.isMerged = isMerged
    }
}

/// What deleting a worktree takes with it. Git no longer lists a worktree removed outside Kelpie, so only its terminals go.
public struct WorktreeDeletion: Sendable, Equatable {
    public let path: String
    public let isListed: Bool
    public let mainBranch: String
    public let branches: [DeletedBranch]
    public let isDirty: Bool
    /// Commits on a detached HEAD that no surviving branch and no base holds. The worktree reflog goes with the folder.
    public let hasDetachedWork: Bool
    public let isLocked: Bool

    public init(
        path: String, isListed: Bool, mainBranch: String, branches: [DeletedBranch], isDirty: Bool, hasDetachedWork: Bool = false, isLocked: Bool = false,
    ) {
        self.path = path
        self.isListed = isListed
        self.mainBranch = mainBranch
        self.branches = branches
        self.isDirty = isDirty
        self.hasDetachedWork = hasDetachedWork
        self.isLocked = isLocked
    }

    public func branches(named names: [String]?) throws(CommandError) -> [DeletedBranch] {
        guard let names else { return branches }
        return try names.map { name throws(CommandError) in
            guard let branch = branches.first(where: { $0.name == name }) else {
                throw .invalidArguments("branches names a branch this worktree did not use")
            }
            return branch
        }
    }

    public func losesWork(deleting deleted: [DeletedBranch]) -> Bool {
        !lostWork(deleting: deleted).isEmpty
    }

    public func lostWork(deleting deleted: [DeletedBranch]) -> [String] {
        let unmerged = deleted.filter { !$0.isMerged }.map { "the branch \($0.name), which is not merged into \(mainBranch)" }
        let changes = isDirty ? ["uncommitted changes"] : []
        let detached = hasDetachedWork ? ["commits on a detached HEAD that \(mainBranch) lacks"] : []
        return unmerged + changes + detached
    }

    /// The command checks again when it runs, so a loss the confirmation did not show fails without force.
    public var arguments: [String: String] {
        var arguments = ["worktree": path, "branches": branches.map(\.name).joined(separator: " ")]
        if isLocked || losesWork(deleting: branches) {
            arguments["force"] = "true"
        }
        return arguments
    }
}

public enum WorktreeBranches {
    /// Git records no creator of a branch, so a worktree owns every branch its HEAD reflog checked out.
    public static func used(reflog: String, current: String?, existing: Set<String>, elsewhere: Set<String>, main: String) -> [String] {
        let checkout = /checkout: moving from (\S+) to (\S+)/
        let named = reflog.split(separator: "\n").flatMap { line in
            line.wholeMatch(of: checkout).map { [String($0.1), String($0.2)] } ?? []
        } + (current.map { [$0] } ?? [])
        return Set(named).filter { existing.contains($0) && !elsewhere.contains($0) && $0 != main }.sorted()
    }
}
