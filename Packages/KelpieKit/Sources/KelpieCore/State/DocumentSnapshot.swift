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
    /// Set on a review: its scope, every file it shows, the file at the top of the screen, and unified or split.
    public let scope: String?
    public let files: [String]?
    public let topFile: String?
    public let layout: String?
    /// Set on a reader: the anchor of the heading at the top of the screen.
    public let topHeading: String?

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
        scope: String? = nil,
        files: [String]? = nil,
        topFile: String? = nil,
        layout: String? = nil,
        topHeading: String? = nil,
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
        self.scope = scope
        self.files = files
        self.topFile = topFile
        self.layout = layout
        self.topHeading = topHeading
    }
}
