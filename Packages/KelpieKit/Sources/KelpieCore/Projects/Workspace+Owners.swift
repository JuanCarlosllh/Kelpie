public extension Workspace {
    /// Each project's worktrees without those an older project lists too. One pass answers for every project, where asking
    /// `project(of:)` per worktree costs the square of that.
    func ownedWorktrees() -> [ProjectID: [Worktree]] {
        var owners: [String: ProjectID] = [:]
        var owned: [ProjectID: [Worktree]] = [:]
        for id in saved.projects.map(\.id).sorted() {
            owned[id] = worktrees(of: id).filter { worktree in
                let owner = owners[worktree.path] ?? id
                owners[worktree.path] = owner
                return owner == id
            }
        }
        return owned
    }
}
