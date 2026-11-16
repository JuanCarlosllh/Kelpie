import AppKit
import KelpieCore
import KelpieTerminal
import SwiftUI

@MainActor
public final class MainWindow: AppStateReporting, WindowCapturing {
    let version: String
    let home: String
    let registry: CommandRegistry
    let terminals: GhosttyTerminals
    let sessions: any SessionHosting
    let layoutStore: any LayoutStoring
    let store: any ProjectStoring
    let worktreeTasks: WorktreeTasks
    let pullRequestTasks: PullRequestTasks
    let jiraTasks: JiraTasks
    private(set) lazy var issueTasks = makeIssueTasks()
    let sourceControlTasks: SourceControlTasks
    let claudeUsage = ClaudeUsageTasks()
    let usagePopover = UsagePopover()
    let workspacesRoot: String
    let model: WorkspaceModel
    let toolbar = WindowToolbar()
    let stack: TerminalStack
    let window: NSWindow
    var workspace: Workspace
    var activity = TerminalActivity()
    var agents = TerminalAgents()
    var controlPanel = ControlPanelBoard()
    var orchestration: Orchestration?
    let sessionTokens = SessionTokenTasks()
    let waitingAlerts = WaitingAlerts()
    var foregrounds = TerminalForegrounds()
    let agentIntegrations: [any AgentIntegration]
    let documentKinds: [any DocumentKind]
    let fileTasks: FileFilterTasks
    let disk: any FileChanging
    let tabs = TabContents()
    var history = TabHistory()
    var restoredTerminals: [TerminalID: SavedTerminal]
    var lastSavedLayout: SavedLayout?
    var layoutSaveTask: Task<Void, Never>?
    private(set) var sidebarSplit: SidebarSplit?
    private var keyObserver: NSObjectProtocol?

    public init(
        version: String,
        home: String,
        registry: CommandRegistry,
        terminals: GhosttyTerminals,
        sessions: any SessionHosting,
        store: any ProjectStoring,
        layoutStore: any LayoutStoring,
        worktrees: any WorktreeManaging,
        pullRequests: any PullRequestFinding,
        jira: any JiraIssueFinding,
        secrets: any SecretStoring,
        workspacesRoot: String,
        agentIntegrations: [any AgentIntegration],
        documentKinds: [any DocumentKind],
        folders: any FolderReading,
        disk: any FileChanging,
        changes: any ChangeReading,
        watcher: any FolderWatching,
        model: WorkspaceModel,
    ) {
        self.version = version
        self.home = home
        self.registry = registry
        self.terminals = terminals
        self.sessions = sessions
        self.store = store
        self.layoutStore = layoutStore
        worktreeTasks = WorktreeTasks(worktrees: worktrees)
        pullRequestTasks = PullRequestTasks(finder: pullRequests)
        jiraTasks = JiraTasks(finder: jira, secrets: secrets)
        sourceControlTasks = SourceControlTasks(reader: changes, watcher: watcher)
        self.workspacesRoot = workspacesRoot
        self.agentIntegrations = agentIntegrations
        self.documentKinds = documentKinds
        fileTasks = FileFilterTasks(model: model, folders: folders)
        self.disk = disk
        self.model = model
        let saved = store.load()
        let restore = Self.restoring(layoutStore.load(), sessions: sessions, projects: saved.projects, home: home, kinds: documentKinds)
        workspace = Workspace(saved: saved, layout: restore?.layout ?? SavedLayout())
        restoredTerminals = Dictionary((restore?.layout.terminals ?? []).map { ($0.id, $0) }) { first, _ in first }
        model.restoreSidebar(from: restore?.layout)
        stack = TerminalStack(model: model)
        window = WindowChrome.window(hosting: MainView(model: model, stack: stack), toolbar: toolbar)
        window.setContentSize(NSSize(width: 1100, height: 720))
        sidebarSplit = SidebarSplit(in: window, model: model)
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.center()
        terminals.onChange = { [weak self] _ in self?.sync() }
        terminals.onCloseRequest = { [weak self] id in try? self?.close(id, force: true) }
        terminals.onFocus = { [weak self] id in self?.surfaceFocused(id) }
        terminals.onActivity = { [weak self] id in self?.noteActivity(id) }
        terminals.onOpenURL = { [weak self] id, url in self?.run(.openBrowser, ["url": url.absoluteString, "beside": String(id.rawValue)]) }
        toolbar.toggleSidebar = { [weak self] in self?.run(.toggleSidebar) }
        toolbar.toggleInspector = { [weak self] in self?.run(.toggleInspector) }
        toolbar.selectInspectorSection = { [weak self] in self?.run(.selectInspectorSection, ["section": $0.rawValue]) }
        toolbar.takeStep = { [weak self] in self?.run($0.command) }
        toolbar.reviewBranch = { [weak self] in self?.toggleBranchReview() }
        watchSideButtons()
        worktreeTasks.onChange = { [weak self] in self?.sync() }
        pullRequestTasks.onChange = { [weak self] in self?.sync() }
        jiraTasks.onChange = { [weak self] in self?.sync() }
        sourceControlTasks.onChange = { [weak self] in self?.sync() }
        sourceControlTasks.onRead = { [weak self] space in self?.refreshTabs(in: space) }
        model.window = self
        let center = NotificationCenter.default
        keyObserver = center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.becameKey() }
        }
        sync()
    }

    public var startFolder: String {
        workspace.startFolder(of: workspace.selected, home: home)
    }

    public func show() {
        window.makeKeyAndOrderFront(nil)
    }

    public func run(_ descriptor: CommandDescriptor, _ arguments: [String: String] = [:]) {
        Task { await answer(descriptor, arguments) }
    }

    /// Nil when the command failed, which the window has then logged and shown.
    @discardableResult
    func answer(_ descriptor: CommandDescriptor, _ arguments: [String: String]) async -> CommandOutput? {
        do {
            return try await registry.run(descriptor.id, arguments: arguments)
        } catch {
            Log.commands.commandFailed(descriptor, from: "the window", error)
            present(error, from: descriptor)
            return nil
        }
    }

    public func chooseProject() {
        show()
        Task {
            guard let path = await ProjectPicker.choose(in: window) else { return }
            run(.addProject, ["path": path])
        }
    }

    public func closeFromMenu(terminal: Bool) {
        if let key = NSApp.keyWindow, key !== window {
            key.performClose(nil)
            return
        }
        guard window.isVisible else { return }
        guard terminal, let focused = workspace.focusedTerminal else { return run(.closeWindow) }
        confirmClose(focused)
    }

    public func close(window number: Int?) throws(CommandError) {
        guard window.isVisible, number == nil || number == window.windowNumber else {
            throw .invalidArguments(number.map { "no window \($0)" } ?? "no window to close")
        }
        window.performClose(nil)
    }

    /// Only the relays end. The hosts and their programs run on for the next launch.
    public func shutdownTerminals() {
        flushLayout()
        terminals.shutdown()
    }

    public func addProject(folder: String) async throws(ProjectStoreError) {
        var next = workspace
        let id = next.add(folder: folder)
        try store.commit(next, to: &workspace)
        sync()
        show()
        await refreshWorktrees(of: [id])
    }

    public func removeProject(_ id: ProjectID?, force: Bool) throws {
        var next = workspace
        let closing = try next.remove(id)
        try requireSafeToEnd(closing, force: force)
        try store.commit(next, to: &workspace)
        for terminal in closing {
            end(terminal)
        }
        sync()
    }

    /// A known space switches at once. The reply waits for the refresh, so a script sees what git lists.
    public func select(_ space: Space) async throws(CommandError) {
        if workspace.contains(space) {
            try choose(space)
        }
        await refreshWorktrees(of: workspace.project(of: space).map { [$0] })
        if workspace.selected != space {
            try choose(space)
        }
    }

    public func select(terminal id: TerminalID) throws(TerminalError) {
        var next = workspace
        try next.selectTerminal(id)
        apply(selection: next)
    }

    public func capture(window number: Int?) async throws(CaptureError) -> Data {
        guard window.isVisible, number == nil || number == window.windowNumber else { throw .noWindow }
        return try await WindowRender.png(of: window)
    }

    func save(_ next: Workspace) {
        do {
            try store.commit(next, to: &workspace)
        } catch {
            Log.projects.error("selection not saved: \(String(describing: error), privacy: .public)")
            workspace = next
        }
    }

    private func becameKey() {
        model.editors = InstalledEditors.current()
        sync()
        Task { await refreshWorktrees() }
    }

    func present(_ error: any Error, from descriptor: CommandDescriptor) {
        guard let text = FailureText.of(error, from: descriptor) else { return }
        let alert = NSAlert()
        alert.messageText = text.message
        alert.informativeText = text.details
        if window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    /// A click in a terminal is a user action, so the focus change runs as a command.
    private func surfaceFocused(_ id: TerminalID) {
        guard workspace.focusedTerminal != id else { return }
        run(.selectTerminal, ["terminal": String(id.rawValue)])
    }

    private func space(holding pane: PaneID) throws(CommandError) -> Space {
        guard let space = workspace.space(of: pane) else { throw .invalidArguments("no pane \(pane.rawValue)") }
        return space
    }

    func sync() {
        activity.forgetSeen(in: workspace)
        followHistory()
        let layout = workspace.layout(of: workspace.selected)
        let keepsSidebarFocus = model.sidebarHasFocus && workspace.selected != model.selected
        stack.show(layout, views: tabs.views(of: layout.terminals), takesFocus: !keepsSidebarFocus && !controlPanel.isShown)
        if !controlPanel.isShown { window.show(WindowTitle(of: workspace.selected, in: workspace)) }
        model.set(\.projects, to: workspace.projects)
        model.set(\.selected, to: workspace.selected)
        model.set(\.missing, to: Set(workspace.projects.filter { !Folder.exists($0.folder) }.map(\.id)))
        model.set(\.repositories, to: repositoryRows())
        updatePullRequestPanel()
        updateSourceControlPanel()
        updateIssuePanel()
        syncExtensions()
        model.set(\.busy, to: worktreeTasks.busy)
        syncAgents()
        syncControlPanel()
        showFiles()
        model.set(\.panes, to: layout.panes.reduce(into: [:]) { strips, pane in
            strips[pane.id] = PaneStrip(tabs: pane.tabs.map(tab), selected: pane.selected, isFocused: pane.id == layout.focused)
        })
        saveLayout()
    }
}

public extension MainWindow {
    func chooseWorktree(in id: ProjectID) {
        guard let project = workspace.project(id) else { return }
        show()
        Task {
            guard let text = await WorktreePrompt.ask(in: window, project: project.name, lookUp: lookUpWorktreeIssue) else { return }
            let argument = JiraIssueInput.classify(text) == .name ? "name" : "issue"
            run(.createWorktree, ["project": String(id.rawValue), argument: text])
        }
    }

    func createWorktree(_ request: WorktreeRequest) async throws {
        let added = try await addWorktree(request)
        try choose(.worktree(added.path))
        _ = try await open(TerminalLaunch(command: nil, workingDirectory: added.path, environment: [:]))
    }

    func refreshWorktrees(of ids: [ProjectID]? = nil) async {
        await worktreeTasks.refresh(workspace.projects.filter { ids?.contains($0.id) ?? true }) { id, list in
            var next = workspace
            next.update(list, of: id)
            save(next)
            sync()
        }
        Task { await refreshPullRequests(of: ids) }
        Task { await refreshJiraIssues() }
    }

    func startFolder(for pane: PaneID?) throws(CommandError) -> String {
        guard let pane else { return startFolder }
        return try workspace.startFolder(of: space(holding: pane), home: home)
    }

    func open(_ launch: TerminalLaunch, in pane: PaneID) async throws -> TerminalID {
        let space = try space(holding: pane)
        return try await start(launch, in: space, pane: pane) { id throws(TerminalError) in
            do { try workspace.open(id, in: pane) } catch { throw .paneRemoved }
        }
    }

    func split(_ pane: PaneID?, side: Side, launching launch: TerminalLaunch) async throws {
        let space = try pane.map { pane throws(CommandError) in try space(holding: pane) } ?? workspace.selected
        _ = try await start(launch, in: space, pane: pane) { id throws(TerminalError) in
            guard let target = pane ?? workspace.layout(of: space).focused else { return workspace.attach(id, to: space) }
            do { try workspace.split(target, side: side, with: id) } catch { throw .paneRemoved }
        }
    }

    func split(_ pane: PaneID?, side: Side, moving terminal: TerminalID) throws(CommandError) {
        try workspace.split(pane, side: side, with: terminal)
        sync()
    }

    func move(_ request: MoveRequest) throws(CommandError) {
        try workspace.move(request.terminal, to: request.pane, index: request.index)
        sync()
    }

    func selectTab(offset: Int) {
        hideControlPanel()
        workspace.selectTab(offset: offset)
        sync()
    }

    func focus(_ target: FocusTarget) {
        workspace.focus(target)
        sync()
    }

    func resize(_ request: ResizeRequest) throws(CommandError) {
        switch request.change {
        case let .points(points): try workspace.resize(request.pane, toward: request.side, points: points, in: stack.bounds)
        case let .ratio(ratio): try workspace.resize(request.pane, toward: request.side, ratio: ratio)
        }
        sync()
    }

    func equalize() {
        workspace.equalize()
        sync()
    }

    func resize(pane: PaneID, toward side: Side, ratio: Double) {
        try? resize(ResizeRequest(pane: pane, side: side, change: .ratio(ratio)))
    }

    func toggleZoom(_ pane: PaneID?) throws(CommandError) {
        try workspace.toggleZoom(pane)
        sync()
    }
}

private extension MainWindow {
    func choose(_ space: Space) throws(CommandError) {
        var next = workspace
        try next.select(space)
        apply(selection: next)
    }

    func apply(selection next: Workspace) {
        let leaves = hideControlPanel()
        save(next)
        sync()
        show()
        if leaves, !model.sidebarHasFocus { focusTerminal() }
    }
}

extension MainWindow {
    /// A dry run of the same workspace change, so the drop highlight never promises what the command refuses.
    func canDrop(_ terminal: TerminalID, on pane: PaneID, side: Side?) -> Bool {
        var copy = workspace
        if let side { return (try? copy.split(pane, side: side, with: terminal)) != nil }
        guard copy.layout(of: copy.selected).pane(of: terminal)?.id != pane else { return false }
        return (try? copy.move(terminal, to: pane, index: nil)) != nil
    }
}
