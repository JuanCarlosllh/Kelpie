public struct DocumentSnapshot: Codable, Sendable, Equatable {
    public let id: TabID
    public let kind: TabKind
    public let location: String
    public let title: String
    public let isEdited: Bool
    public let isFocused: Bool
    public let pane: PaneID?
    public let project: ProjectID?
    public let worktree: String?
    /// Set on a preview tab, which the next file opened the same way replaces.
    public let isPreview: Bool?

    public init(
        id: TabID,
        kind: TabKind,
        location: String,
        title: String,
        isEdited: Bool,
        isFocused: Bool,
        pane: PaneID?,
        project: ProjectID?,
        worktree: String?,
        isPreview: Bool? = nil,
    ) {
        self.id = id
        self.kind = kind
        self.location = location
        self.title = title
        self.isEdited = isEdited
        self.isFocused = isFocused
        self.pane = pane
        self.project = project
        self.worktree = worktree
        self.isPreview = isPreview
    }
}
