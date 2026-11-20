import Foundation
import KelpieCore
import KelpieEditor
import KelpieThemes
import Observation
import SwiftUI

struct TerminalTab: Identifiable, Equatable {
    let id: TabID
    let title: String
    let exitCode: UInt32?
    let hasActivity: Bool
    let agent: AgentState?
    var isEdited = false
    var isPreview = false
    var foreground: String?
    var symbol: String?
}

struct PaneStrip: Equatable {
    let tabs: [TerminalTab]
    let selected: TabID
    let isFocused: Bool
}

@MainActor
@Observable
public final class WorkspaceModel {
    var projects: [Project] = []
    var selected = Space.scratchpad
    var missing: Set<ProjectID> = []
    var repositories: [ProjectID: RepositoryRows] = [:]
    var busy: Set<ProjectID> = []
    var collapsed: Set<ProjectID> = []
    var openDetached: Set<ProjectID> = []
    var sidebarSelection = SidebarSelection()
    var checkingDeletion: Set<String> = []
    var projectOrder = ProjectOrder.manual
    var groupBy = SidebarGrouping.project
    var agents: [Space: [AgentLine]] = [:]
    var agentsCollapsed: Set<Space> = []
    var controlPanel = ControlPanelBoard() {
        didSet { if isControlPanelShown != controlPanel.isShown { isControlPanelShown = controlPanel.isShown } }
    }

    /// Stored apart from the board, so a tool start that changes the board's activity redraws only the board.
    private(set) var isControlPanelShown = false
    var workerRows: [WorkerRow] = []
    var cloneRequests: [CloneRequest] = []
    var isOrchestratorRunning = false
    var orchestratorAgent: AgentState?
    /// What the hooks report, which the sidebar shows too, so the tray never disagrees with it.
    var orchestratorSubagents: [Subagent] = []
    var orchestratorSince: Date?
    var workerCap = 4
    var isWorkerFormShown = false
    var workerForm = WorkerStartForm()
    @ObservationIgnored var lastWorktreeSegment: WorktreeForm.Segment?
    var waitingBadge = 0
    var controlPanelFocusRequested = false
    var panes: [PaneID: PaneStrip] = [:]
    var sidebar = NavigationSplitViewVisibility.all
    var sidebarFocusRequested = false
    var sidebarSearch = SidebarSearch("")
    var showsSidebarSearchSetting = true
    /// Set while View > Search Sidebar shows the field that the setting hides.
    var isSidebarSearchSummoned = false
    var sidebarSearchFocusRequest = 0
    var isInspectorPresented = false
    var inspectorSection = InspectorSection.files
    var pullRequestPanel = PullRequestPanel.absent(.scratchpad)
    var issuePanel = IssuePanel.absent(.scratchpad)
    var sourceControlPanel = SourceControlPanel.absent(.scratchpad)
    var files = FileTree()
    var fileVisibility = FileVisibility()
    var diffLayout = DiffLayout.unified
    var workerPlacement = WorkerPlacement.left
    @ObservationIgnored var diffOptions = DiffOptions()
    @ObservationIgnored var editorStyle = EditorStyle()
    /// The bundled and imported themes that every editor style reads.
    @ObservationIgnored public var themes: any ThemeLoading = ThemeLibrary.bundled
    var fileFilter = FileFilterState()
    @ObservationIgnored var selectedFiles: [FolderEntry] = []
    var editors = InstalledEditors.current()
    @ObservationIgnored var sidebarWidth: Double?
    var workerColumnWidth: Double?
    var previewedWorker: SessionID?
    var previewsOrchestrator = false
    var previewTab = PreviewRequest.Tab.activity
    var orchestratorView = OrchestratorView.conversation
    var conversation = ConversationState.notStarted
    var conversationDraft = ""
    var conversationImages: [DraftImage] = []
    var outbox = Outbox()
    var orchestratorPrompt: AgentPrompt?
    var conversationFailure: String?
    var orchestratorContext: ContextUsage?
    var preview: ShownPreview?
    @ObservationIgnored var orchestratorActivitySeen: Date?
    var unseenOrchestratorActivity = 0
    @ObservationIgnored var sidebarHasFocus = false
    @ObservationIgnored weak var window: MainWindow?
    @ObservationIgnored lazy var commands: (CommandDescriptor, [String: String]) -> Void = { [weak self] in self?.window?.run($0, $1) }
    @ObservationIgnored lazy var entryCreation: (CommandDescriptor, [String: String]) async -> String? = { [weak self] in
        await self?.window?.createEntry($0, $1)
    }

    @ObservationIgnored private(set) lazy var pullRequestCard = PullRequestCard(model: self)

    public init() {}

    public var isSidebarVisible: Bool {
        sidebar != .detailOnly
    }

    var shownWorkerPlacement: WorkerPlacement? {
        selected == .orchestrator ? workerPlacement : nil
    }

    var shownInspectorSection: InspectorSection? {
        isInspectorPresented ? inspectorSection : nil
    }

    func restoreSidebar(from layout: SavedLayout?) {
        sidebarWidth = layout?.sidebarWidth
        workerColumnWidth = layout?.workerColumnWidth
        previewedWorker = layout?.previewedWorker
        projectOrder = layout?.projectOrder ?? .manual
        groupBy = layout?.groupBy ?? .project
    }

    func run(_ descriptor: CommandDescriptor, _ arguments: [String: String] = [:]) {
        commands(descriptor, arguments)
    }

    /// The menu names the entry in the tree, where filter results would hide it.
    func createEntry(_ descriptor: CommandDescriptor, _ arguments: [String: String]) async -> String? {
        guard let path = await entryCreation(descriptor, arguments) else { return nil }
        if !fileFilter.query.isEmpty { run(.filterFiles, ["query": ""]) }
        return path
    }

    func placeWorkers(_ placement: WorkerPlacement) {
        run(.setSetting, ["key": SettingDescriptor.workerPlacement.key.rawValue, "value": placement.rawValue])
    }

    func addProject() {
        window?.chooseProject()
    }

    func createWorktree(in project: ProjectID) {
        window?.chooseWorktree(in: project)
    }

    func deleteWorktree(_ path: String) {
        window?.confirmDeletion(of: path)
    }

    func deleteWorktrees(_ paths: [String]) {
        window?.confirmDeletion(of: paths)
    }

    func closeTab(_ id: TabID) {
        window?.confirmClose(id)
    }

    func closeOtherTabs(_ id: TabID) {
        window?.confirmCloseOthers(id)
    }

    func removeProject(_ id: ProjectID) {
        window?.confirmRemoval(of: id)
    }

    func focusTerminal() {
        window?.focusTerminal()
    }

    func expandFolder(_ path: String) {
        window?.expandFolder(path)
    }

    func collapseFolder(_ path: String) {
        window?.collapseFolder(path)
    }

    /// Only a click sends a binary to its default app. Over the socket, file.open refuses it.
    func openFile(_ path: String) {
        guard !TextFile.isBinary(path) else {
            NSWorkspace.shared.open(URL(filePath: path))
            return
        }
        run(MarkdownLink.isMarkdown(path) ? .openMarkdown : .openFile, ["path": path])
    }

    func openDiff(_ file: SourceControlContent.File, preview: Bool) {
        window?.openDiff(file, preview: preview)
    }

    func openReview(_ scope: DiffScope, preview: Bool = false) {
        window?.openReview(scope, preview: preview)
    }

    func openChangedFile(_ file: SourceControlContent.File) {
        window?.openChangedFile(file)
    }

    /// The header only shows with a folder, so there is no error to report.
    func filterFiles(_ query: String) {
        try? window?.filterFiles(query)
    }

    func focusFileList() {
        window?.focusFileList()
    }

    func followInspector() {
        window?.toolbar.showInspector(shownInspectorSection)
        window?.updatePullRequestPanel()
        window?.updateSourceControlPanel()
        window?.updateIssuePanel()
    }

    func issueIcon(tracker: String, at url: URL?) -> NSImage? {
        url.flatMap { window?.issueTasks.tracker(tracker)?.icon(at: $0) }
    }

    func issueTrackerName(_ tracker: String) -> String {
        window?.issueTasks.tracker(tracker)?.name ?? tracker
    }

    func pullRequest(of space: Space) -> PullRequest? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): repositories[id]?.basePullRequest
        case let .worktree(path): repositories.values.lazy.flatMap(\.worktrees).first { $0.path == path }?.pullRequest
        }
    }

    func resizeSidebar(to width: Double) {
        guard isSidebarVisible else { return }
        sidebarWidth = width
        window?.saveLayout()
    }

    func resizeWorkerColumn(to width: Double) {
        workerColumnWidth = WorkerColumn.width(width)
        window?.saveLayout()
    }

    func toggle(_ project: ProjectID) {
        if collapsed.remove(project) == nil { collapsed.insert(project) }
    }

    func toggleDetached(_ project: ProjectID) {
        if openDetached.remove(project) == nil { openDetached.insert(project) }
    }

    func toggle(_ fold: SidebarFold) {
        switch fold {
        case let .project(project): toggle(project)
        case let .detached(project): toggleDetached(project)
        }
    }

    func canDrop(_ terminal: TabID?, on pane: PaneID, side: Side?) -> Bool {
        guard let terminal, let window else { return false }
        return window.canDrop(terminal, on: pane, side: side)
    }

    /// A drop on a strip moves the tab to that slot of the pane.
    func drop(_ data: Data?, into pane: PaneID, slot: Int) {
        guard let terminal = TerminalDrag.terminal(in: data), let tabs = panes[pane]?.tabs.map(\.id) else { return }
        let index = TerminalDrag.index(slot: slot, dragging: terminal, in: tabs)
        run(.moveTerminal, ["terminal": String(terminal.rawValue), "pane": String(pane.rawValue), "index": String(index)])
    }

    /// A drop on a pane edge splits it, and a drop on its centre moves the tab in.
    func drop(_ data: Data?, onto pane: PaneID, side: Side?) {
        guard let terminal = TerminalDrag.terminal(in: data) else { return }
        var arguments = ["terminal": String(terminal.rawValue), "pane": String(pane.rawValue)]
        guard let side else { return run(.moveTerminal, arguments) }
        arguments["direction"] = side.rawValue
        run(.splitPane, arguments)
    }

    func projectIndex(moving project: ProjectID, by offset: Int) -> Int? {
        SidebarRow.index(moving: project, by: offset, in: projects.map(\.id))
    }

    func moveProject(_ project: ProjectID, by offset: Int) {
        guard canReorder, let index = projectIndex(moving: project, by: offset) else { return }
        run(.moveProject, ["project": String(project.rawValue), "index": String(index)])
    }

    /// A drop between project groups moves the project to that slot.
    func dropProject(_ project: ProjectID, slot: Int) {
        let index = ProjectDrag.index(slot: slot, dragging: project, in: projects.map(\.id))
        run(.moveProject, ["project": String(project.rawValue), "index": String(index)])
    }

    func resize(_ divider: SplitDivider, ratio: Double) {
        window?.resize(pane: divider.pane, toward: divider.side, ratio: ratio)
    }
}

struct MainView: View {
    let model: WorkspaceModel
    let stack: TerminalStack

    var body: some View {
        NavigationSplitView(columnVisibility: Bindable(model).sidebar) {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(
                    min: SidebarSplit.widths.lowerBound,
                    ideal: model.sidebarWidth ?? SidebarSplit.standardWidth,
                    max: SidebarSplit.widths.upperBound,
                )
        } detail: {
            VStack(spacing: 0) {
                if model.selected == .orchestrator, !model.isControlPanelShown { OrchestratorHeaderView(model: model) }
                spaceContent
            }
        }
        .inspector(isPresented: Bindable(model).isInspectorPresented) {
            Inspector(model: model)
                .inspectorColumnWidth(min: Inspector.widths.lowerBound, ideal: Inspector.standardWidth, max: Inspector.widths.upperBound)
        }
        .frame(minWidth: 720, minHeight: 440)
        .onChange(of: model.sidebar) { model.pullRequestCard.dismiss() }
        .onChange(of: model.shownInspectorSection) { model.followInspector() }
    }

    private var spaceContent: some View {
        HStack(spacing: 0) {
            if model.shownWorkerPlacement == .left { WorkerDashboardView(model: model) }
            VStack(spacing: 0) {
                TerminalStackPane(stack: stack)
                    .overlay(alignment: .top) { Divider().allowsHitTesting(false) }
                    .overlay {
                        if model.panes.isEmpty, model.selected != .orchestrator || model.orchestratorView == .terminal {
                            ContentUnavailableView(
                                "No Terminals",
                                systemImage: "pawprint",
                                description: Text("Open a terminal here with Command-T."),
                            )
                        }
                    }
                if model.shownWorkerPlacement == .bottom { WorkerDashboardView(model: model) }
            }
            .frame(minWidth: model.shownWorkerPlacement?.isBeside == true ? WorkerColumn.terminalMinWidth : nil)
            if model.shownWorkerPlacement == .right { WorkerDashboardView(model: model) }
        }
        .overlay {
            if model.isControlPanelShown { ControlPanelView(model: model) }
        }
    }
}
