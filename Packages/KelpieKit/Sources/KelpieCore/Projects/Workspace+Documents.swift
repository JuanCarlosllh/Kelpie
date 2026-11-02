public extension Workspace {
    func document(_ id: TabID) -> SavedDocument? {
        documents[id]
    }

    /// Opening a location again selects its tab, so at most one tab holds it.
    func tab(_ kind: TabKind, at location: String) -> TabID? {
        documents.values.first { $0.kind == kind && $0.location == location }?.id
    }

    /// The longest worktree that holds the path, then the deepest project folder, then the Scratchpad.
    func space(containing path: String) -> Space {
        let holds = { (folder: String) in path == folder || path.hasPrefix(folder + "/") }
        if let worktree = projects.flatMap({ worktrees(of: $0.id) }).map(\.path).filter(holds).max(by: { $0.count < $1.count }) {
            return .worktree(worktree)
        }
        let project = projects.filter { holds($0.folder) }.max { $0.folder.count < $1.folder.count }
        return project.map { .project($0.id) } ?? .scratchpad
    }
}
