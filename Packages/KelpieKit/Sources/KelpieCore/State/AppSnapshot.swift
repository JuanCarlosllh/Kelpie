import CoreGraphics

public struct AppSnapshot: Codable, Sendable, Equatable {
    public let version: String
    public let windows: [WindowSnapshot]
    public let projects: [Project]
    public let selectedProject: ProjectID?
    public let selectedWorktree: String?
    public let terminals: [TerminalSnapshot]
    public let documents: [DocumentSnapshot]
    public let layouts: [LayoutSnapshot]
    public let worktrees: [WorktreeSnapshot]
    public var settings: SettingsSnapshot?
    public var extensions: [ExtensionSnapshot]?
    public var extensionPopup: ExtensionPopupSnapshot?
    public var claudeUsage: ClaudeUsageSnapshot?
    public var orchestrator: OrchestratorSnapshot?
    /// Missing while no space has a companion.
    public var companions: [CompanionSnapshot]?

    public init(
        version: String,
        windows: [WindowSnapshot],
        projects: [Project] = [],
        selectedProject: ProjectID? = nil,
        selectedWorktree: String? = nil,
        terminals: [TerminalSnapshot] = [],
        documents: [DocumentSnapshot] = [],
        layouts: [LayoutSnapshot] = [],
        worktrees: [WorktreeSnapshot] = [],
    ) {
        self.version = version
        self.windows = windows
        self.projects = projects
        self.selectedProject = selectedProject
        self.selectedWorktree = selectedWorktree
        self.terminals = terminals.sorted { $0.id < $1.id }
        self.documents = documents.sorted { $0.id < $1.id }
        self.layouts = layouts
        self.worktrees = worktrees
    }
}

public struct WindowSnapshot: Codable, Sendable, Equatable {
    public let number: Int
    public let title: String
    public let subtitle: String
    public let isKey: Bool
    public let frame: CGRect
    public let isSidebarVisible: Bool
    public let isSidebarFocused: Bool
    public let projectOrder: ProjectOrder
    public let groupBy: SidebarGrouping
    /// What the sidebar lists, in its order: projects in Project grouping, the groups of spaces otherwise.
    public let sidebarGroups: [SidebarGroupSnapshot]
    /// The text of the sidebar's search field, set while it filters.
    public let sidebarSearch: String?
    public let isInspectorVisible: Bool
    public let inspectorSection: InspectorSection
    public let canGoBack: Bool
    public let canGoForward: Bool
    public let pullRequestCard: PullRequestCardSnapshot?
    /// Set while the inspector shows its Pull Request section.
    public let pullRequestPanel: PullRequestPanelSnapshot?
    /// Set while the inspector shows its Source Control section.
    public let sourceControlPanel: SourceControlPanelSnapshot?
    /// Set while the inspector shows its Files section.
    public let filesPanel: FilesPanelSnapshot?
    /// Set while the inspector shows its Issue section.
    public let issuePanel: IssuePanelSnapshot?
    public let controlPanel: ControlPanelSnapshot?

    public init(
        number: Int,
        title: String,
        subtitle: String = "",
        isKey: Bool,
        frame: CGRect,
        isSidebarVisible: Bool = true,
        isSidebarFocused: Bool = false,
        projectOrder: ProjectOrder = .manual,
        groupBy: SidebarGrouping = .project,
        sidebarGroups: [SidebarGroupSnapshot] = [],
        sidebarSearch: String? = nil,
        isInspectorVisible: Bool = false,
        inspectorSection: InspectorSection = .files,
        canGoBack: Bool = false,
        canGoForward: Bool = false,
        pullRequestCard: PullRequestCardSnapshot? = nil,
        pullRequestPanel: PullRequestPanelSnapshot? = nil,
        sourceControlPanel: SourceControlPanelSnapshot? = nil,
        filesPanel: FilesPanelSnapshot? = nil,
        issuePanel: IssuePanelSnapshot? = nil,
        controlPanel: ControlPanelSnapshot? = nil,
    ) {
        self.number = number
        self.title = title
        self.subtitle = subtitle
        self.isKey = isKey
        self.frame = frame
        self.isSidebarVisible = isSidebarVisible
        self.isSidebarFocused = isSidebarFocused
        self.projectOrder = projectOrder
        self.groupBy = groupBy
        self.sidebarGroups = sidebarGroups
        self.sidebarSearch = sidebarSearch
        self.isInspectorVisible = isInspectorVisible
        self.inspectorSection = inspectorSection
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.pullRequestCard = pullRequestCard
        self.pullRequestPanel = pullRequestPanel
        self.sourceControlPanel = sourceControlPanel
        self.filesPanel = filesPanel
        self.issuePanel = issuePanel
        self.controlPanel = controlPanel
    }
}

public struct SidebarGroupSnapshot: Codable, Sendable, Equatable {
    /// `project-<id>`, or a group id such as `agents-waiting`, `pullRequests-none` or `all`.
    public let id: String
    /// Space arguments, as `space.select` takes them.
    public let spaces: [String]

    public init(id: String, spaces: [String]) {
        self.id = id
        self.spaces = spaces
    }
}

public struct SettingsSnapshot: Codable, Sendable, Equatable {
    /// The window number while the settings window is visible, for `screenshot --window`.
    public let window: Int?
    public let section: SettingSection
    public let query: String
    public let values: [SettingKey: SettingValue]
    public let jira: JiraSettingsSnapshot
    public let themes: ThemesSnapshot

    public init(
        window: Int?,
        section: SettingSection,
        query: String,
        values: [SettingKey: SettingValue],
        jira: JiraSettingsSnapshot = JiraSettingsSnapshot(hasToken: false, problem: nil),
        themes: ThemesSnapshot = ThemesSnapshot(),
    ) {
        self.window = window
        self.section = section
        self.query = query
        self.values = values
        self.jira = jira
        self.themes = themes
    }
}

/// The imported VS Code extensions, whether an import runs, why the last change failed, and what the last import added.
public struct ThemesSnapshot: Codable, Sendable, Equatable {
    public let extensions: [ImportedExtension]
    public let isImporting: Bool
    public let problem: String?
    public let lastImport: ThemeImport?

    public init(extensions: [ImportedExtension] = [], isImporting: Bool = false, problem: String? = nil, lastImport: ThemeImport? = nil) {
        self.extensions = extensions
        self.isImporting = isImporting
        self.problem = problem
        self.lastImport = lastImport
    }
}

/// Whether the Keychain holds a token for the current site and email, never the token itself.
public struct JiraSettingsSnapshot: Codable, Sendable, Equatable {
    public let hasToken: Bool
    public let problem: String?

    public init(hasToken: Bool, problem: String?) {
        self.hasToken = hasToken
        self.problem = problem
    }
}
