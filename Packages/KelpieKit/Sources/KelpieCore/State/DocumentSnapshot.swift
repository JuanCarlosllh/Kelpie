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
    /// Set on a browser tab: whether its page loads, where its history can move, its inspector, and why the last load failed.
    public let isLoading: Bool?
    public let canGoBack: Bool?
    public let canGoForward: Bool?
    public let inspector: String?
    public let problem: String?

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
        isLoading: Bool? = nil,
        canGoBack: Bool? = nil,
        canGoForward: Bool? = nil,
        inspector: String? = nil,
        problem: String? = nil,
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
        self.isLoading = isLoading
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.inspector = inspector
        self.problem = problem
    }
}
