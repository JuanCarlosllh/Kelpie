public struct LayoutSnapshot: Codable, Sendable, Equatable {
    public let project: ProjectID?
    public let worktree: String?
    public let root: PaneNode?
    public let focusedPane: PaneID?
    public let zoomedPane: PaneID?

    public init(project: ProjectID?, worktree: String? = nil, root: PaneNode?, focusedPane: PaneID?, zoomedPane: PaneID?) {
        self.project = project
        self.worktree = worktree
        self.root = root
        self.focusedPane = focusedPane
        self.zoomedPane = zoomedPane
    }

    /// A worktree space reports its owner as `project`, so scripts tell worktree layouts apart by `worktree`.
    public init(space: Space, project: ProjectID?, layout: PaneLayout) {
        self.init(project: project, worktree: space.worktreePath, root: layout.root, focusedPane: layout.focused, zoomedPane: layout.zoomed)
    }
}
