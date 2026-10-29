public struct LayoutSnapshot: Codable, Sendable, Equatable {
    public let project: ProjectID?
    public let root: PaneNode?
    public let focusedPane: PaneID?
    public let zoomedPane: PaneID?

    public init(project: ProjectID?, root: PaneNode?, focusedPane: PaneID?, zoomedPane: PaneID?) {
        self.project = project
        self.root = root
        self.focusedPane = focusedPane
        self.zoomedPane = zoomedPane
    }

    public init(space: Space, layout: PaneLayout) {
        self.init(project: space.projectID, root: layout.root, focusedPane: layout.focused, zoomedPane: layout.zoomed)
    }
}
