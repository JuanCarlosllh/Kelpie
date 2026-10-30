import AppKit
import KelpieCore
import KelpieTerminal
import SwiftUI

@MainActor
public final class MainWindow: AppStateReporting, WindowCapturing {
    let version: String
    private let home: String
    private let registry: CommandRegistry
    let terminals: GhosttyTerminals
    private let store: any ProjectStoring
    private let worktreeTasks: WorktreeTasks
    private let workspacesRoot: String
    let model: WorkspaceModel
    private let toolbar = WindowToolbar()
    private let stack: TerminalStack
    let window: NSWindow
    private(set) var workspace: Workspace
    var activity = TerminalActivity()
    private var keyObserver: NSObjectProtocol?

    public init(
        version: String,
        home: String,
        registry: CommandRegistry,
        terminals: GhosttyTerminals,
        store: any ProjectStoring,
        worktrees: any WorktreeManaging,
        workspacesRoot: String,
        model: WorkspaceModel,
    ) {
        self.version = version
        self.home = home
        self.registry = registry
        self.terminals = terminals
        self.store = store
        worktreeTasks = WorktreeTasks(worktrees: worktrees)
        self.workspacesRoot = workspacesRoot
        self.model = model
        workspace = Workspace(saved: store.load())
        stack = TerminalStack(model: model)
        window = WindowChrome.window(hosting: MainView(model: model, stack: stack), toolbar: toolbar)
        window.setContentSize(NSSize(width: 1100, height: 720))
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.center()
        terminals.onChange = { [weak self] _ in self?.sync() }
        terminals.onCloseRequest = { [weak self] id in try? self?.close(id) }
        terminals.onFocus = { [weak self] id in self?.surfaceFocused(id) }
        terminals.onActivity = { [weak self] id in self?.noteActivity(id) }
        toolbar.toggleSidebar = { [weak self] in self?.run(.toggleSidebar) }
        worktreeTasks.onChange = { [weak self] in self?.sync() }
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
        Task {
            do {
                try await registry.run(descriptor.id, arguments: arguments)
            } catch {
                Log.commands.error("\(descriptor.id.rawValue, privacy: .public) failed from the window: \(String(describing: error), privacy: .public)")
                present(error, from: descriptor)
            }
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
        run(terminal && workspace.focusedTerminal != nil ? .closeTerminal : .closeWindow)
    }

    public func close(window number: Int?) throws(CommandError) {
        guard window.isVisible, number == nil || number == window.windowNumber else {
            throw .invalidArguments(number.map { "no window \($0)" } ?? "no window to close")
        }
        window.performClose(nil)
    }

    public func shutdownTerminals() {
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

    public func removeProject(_ id: ProjectID?) throws {
        var next = workspace
        let closing = try next.remove(id)
        try store.commit(next, to: &workspace)
        for terminal in closing {
            try? end(terminal)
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

    public func capture(window number: Int?) throws(CaptureError) -> Data {
        guard window.isVisible, number == nil || number == window.windowNumber, let frameView = window.contentView?.superview else {
            throw .noWindow
        }
        return try WindowRender.png(of: frameView)
    }

    private func choose(_ space: Space) throws(CommandError) {
        var next = workspace
        try next.select(space)
        apply(selection: next)
    }

    private func apply(selection next: Workspace) {
        save(next)
        sync()
        show()
    }

    private func save(_ next: Workspace) {
        do {
            try store.commit(next, to: &workspace)
        } catch {
            Log.projects.error("selection not saved: \(String(describing: error), privacy: .public)")
            workspace = next
        }
    }

    private func becameKey() {
        sync()
        Task { await refreshWorktrees() }
    }

    private func title(of space: Space) -> String {
        let project = workspace.project(of: space).flatMap { workspace.project($0) }
        return switch space {
        case .scratchpad: "Scratchpad"
        case .project: project?.name ?? "Scratchpad"
        case let .worktree(path): "\(project?.name ?? "")/\(URL(fileURLWithPath: path).lastPathComponent)"
        }
    }

    private func present(_ error: any Error, from descriptor: CommandDescriptor) {
        let reason = switch error {
        case let CommandError.invalidArguments(reason): reason
        case let error as CustomStringConvertible: error.description
        default: String(describing: error)
        }
        let alert = NSAlert()
        alert.messageText = "\(descriptor.title.trimmingCharacters(in: ["…"])) failed"
        alert.informativeText = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        if window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    func end(_ id: TerminalID) throws(TerminalError) {
        try terminals.close(id)
        workspace.detach(id)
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

    /// The admit check runs after the login-environment await, so a pane closed meanwhile gets no child.
    private func start(
        _ launch: TerminalLaunch,
        in space: Space,
        pane: PaneID?,
        place: (TerminalID) throws(TerminalError) -> Void,
    ) async throws(TerminalError) -> TerminalID {
        let terminal = try await terminals.open(launch) { () throws(TerminalError) in
            guard workspace.contains(space) else { throw .spaceRemoved }
            if let pane, workspace.space(of: pane) != space { throw .paneRemoved }
        }
        stack.add(terminal.view)
        do throws(TerminalError) {
            try place(terminal.id)
        } catch {
            try? terminals.close(terminal.id)
            throw error
        }
        sync()
        show()
        return terminal.id
    }

    func resolve(_ id: TerminalID?) throws(TerminalError) -> TerminalID {
        guard let id else {
            guard let focused = workspace.focusedTerminal else { throw .noTerminal }
            return focused
        }
        guard terminals.status(of: id) != nil else { throw .unknown(id) }
        return id
    }

    func sync() {
        activity.forgetSeen(in: workspace)
        let layout = workspace.layout(of: workspace.selected)
        let keepsSidebarFocus = model.sidebarHasFocus && workspace.selected != model.selected
        stack.show(layout, views: layout.terminals.reduce(into: [:]) { views, id in views[id] = terminals.view(of: id) }, takesFocus: !keepsSidebarFocus)
        window.title = title(of: workspace.selected)
        model.projects = workspace.projects
        model.selected = workspace.selected
        model.missing = Set(workspace.projects.filter { !Folder.exists($0.folder) }.map(\.id))
        model.repositories = workspace.projects.reduce(into: [:]) { rows, project in
            guard let base = workspace.base(of: project.id) else { return }
            let worktrees = ownedWorktrees(of: project.id).map { WorktreeRow($0, isMissing: isMissing($0)) }
            rows[project.id] = RepositoryRows(base: base, worktrees: worktrees)
        }
        model.creating = worktreeTasks.creating
        model.panes = layout.panes.reduce(into: [:]) { strips, pane in
            let tabs = pane.tabs.map { id in
                let status = terminals.status(of: id)
                return TerminalTab(id: id, title: status?.title ?? "Terminal", exitCode: status?.exitCode, hasActivity: activity.terminals.contains(id))
            }
            strips[pane.id] = PaneStrip(tabs: tabs, selected: pane.selected, isFocused: pane.id == layout.focused)
        }
    }
}

extension MainWindow: TerminalHosting {
    public func open(_ launch: TerminalLaunch) async throws(TerminalError) -> TerminalID {
        let space = workspace.selected
        return try await start(launch, in: space, pane: nil) { id in workspace.attach(id, to: space) }
    }

    public func close(_ id: TerminalID?) throws(TerminalError) {
        try end(resolve(id))
        sync()
    }

    public func text(of id: TerminalID?) throws(TerminalError) -> String {
        try terminals.text(of: resolve(id))
    }
}

public extension MainWindow {
    func chooseWorktree(in id: ProjectID) {
        guard let project = workspace.project(id) else { return }
        show()
        Task {
            guard let name = await WorktreePrompt.ask(in: window, project: project.name) else { return }
            run(.createWorktree, ["project": String(id.rawValue), "name": name])
        }
    }

    func createWorktree(_ request: WorktreeRequest) async throws {
        let project = try workspace.targetProject(request.project)
        let path = "\(workspacesRoot)/\(project.name)/\(request.name.folder)"
        try await worktreeTasks.add(at: path, in: project)
        await refreshWorktrees(of: [project.id])
        model.collapsed.remove(project.id)
        try choose(.worktree(Folder.realPath(path) ?? path))
        _ = try await open(TerminalLaunch(command: nil, workingDirectory: path, environment: [:]))
    }

    func refreshWorktrees(of ids: [ProjectID]? = nil) async {
        await worktreeTasks.refresh(workspace.projects.filter { ids?.contains($0.id) ?? true }) { id, list in
            var next = workspace
            next.update(list, of: id)
            save(next)
            sync()
        }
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

extension MainWindow {
    /// A dry run of the same workspace change, so the drop highlight never promises what the command refuses.
    func canDrop(_ terminal: TerminalID, on pane: PaneID, side: Side?) -> Bool {
        var copy = workspace
        if let side { return (try? copy.split(pane, side: side, with: terminal)) != nil }
        guard copy.layout(of: copy.selected).pane(of: terminal)?.id != pane else { return false }
        return (try? copy.move(terminal, to: pane, index: nil)) != nil
    }
}
