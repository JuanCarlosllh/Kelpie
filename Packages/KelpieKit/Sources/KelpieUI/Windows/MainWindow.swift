import AppKit
import KelpieCore
import KelpieTerminal
import SwiftUI

@MainActor
public final class MainWindow: AppStateReporting, WindowCapturing {
    private let version: String
    private let home: String
    private let registry: CommandRegistry
    private let terminals: GhosttyTerminals
    private let store: any ProjectStoring
    private let model = WorkspaceModel()
    private let stack: TerminalStack
    private let window: NSWindow
    private var workspace: Workspace
    private var keyObserver: NSObjectProtocol?

    public init(version: String, home: String, registry: CommandRegistry, terminals: GhosttyTerminals, store: any ProjectStoring) {
        self.version = version
        self.home = home
        self.registry = registry
        self.terminals = terminals
        self.store = store
        workspace = Workspace(saved: store.load())
        stack = TerminalStack(model: model)
        let host = NSHostingController(rootView: MainView(model: model, stack: stack))
        host.sceneBridgingOptions = [.toolbars]
        window = NSWindow(contentViewController: host)
        window.setContentSize(NSSize(width: 1100, height: 720))
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.center()
        terminals.onChange = { [weak self] _ in self?.sync() }
        terminals.onCloseRequest = { [weak self] id in try? self?.close(id) }
        terminals.onFocus = { [weak self] id in self?.surfaceFocused(id) }
        model.window = self
        let center = NotificationCenter.default
        keyObserver = center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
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

    public func addProject(folder: String) throws(ProjectStoreError) {
        var next = workspace
        next.add(folder: folder)
        try store.commit(next, to: &workspace)
        sync()
        show()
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

    public func select(_ space: Space) throws(CommandError) {
        var next = workspace
        try next.select(space)
        apply(selection: next)
    }

    public func select(terminal id: TerminalID) throws(TerminalError) {
        var next = workspace
        try next.selectTerminal(id)
        apply(selection: next)
    }

    public func snapshot() -> AppSnapshot {
        let focused = workspace.focusedTerminal
        let spaces = [Space.scratchpad] + workspace.projects.flatMap { project in
            [Space.project(project.id)] + ownedWorktrees(of: project.id).map { Space.worktree($0.path) }
        }
        let terminalSnapshots = spaces.flatMap { space in
            let layout = workspace.layout(of: space)
            return layout.terminals.compactMap { id -> TerminalSnapshot? in
                guard let status = terminals.status(of: id) else { return nil }
                return TerminalSnapshot(
                    id: id,
                    project: workspace.project(of: space),
                    title: status.title,
                    workingDirectory: status.workingDirectory,
                    exitCode: status.exitCode,
                    isFocused: id == focused,
                    pane: layout.pane(of: id)?.id,
                    worktree: space.worktreePath,
                )
            }
        }
        let windows = window.isVisible
            ? [WindowSnapshot(number: window.windowNumber, title: window.title, isKey: window.isKeyWindow, frame: window.frame)]
            : []
        return AppSnapshot(
            version: version,
            windows: windows,
            projects: workspace.projects,
            selectedProject: workspace.project(of: workspace.selected),
            selectedWorktree: workspace.selected.worktreePath,
            terminals: terminalSnapshots,
            layouts: spaces.map { LayoutSnapshot(space: $0, project: workspace.project(of: $0), layout: workspace.layout(of: $0)) },
            worktrees: workspace.projects.flatMap(worktreeSnapshots),
        )
    }

    private func worktreeSnapshots(of project: Project) -> [WorktreeSnapshot] {
        let base = workspace.base(of: project.id)
        return ((base.map { [$0] } ?? []) + ownedWorktrees(of: project.id)).map { worktree in
            WorktreeSnapshot(project: project.id, worktree: worktree, isBase: worktree == base, isMissing: worktree.isPrunable || !Folder.exists(worktree.path))
        }
    }

    /// Two projects of one repository can list the same worktree, and its space belongs to only one of them.
    private func ownedWorktrees(of id: ProjectID) -> [Worktree] {
        workspace.worktrees(of: id).filter { workspace.project(of: .worktree($0.path)) == id }
    }

    public func capture(window number: Int?) throws(CaptureError) -> Data {
        guard window.isVisible, number == nil || number == window.windowNumber, let frameView = window.contentView?.superview else {
            throw .noWindow
        }
        return try WindowRender.png(of: frameView)
    }

    private func apply(selection next: Workspace) {
        do {
            try store.commit(next, to: &workspace)
        } catch {
            Log.projects.error("selection not saved: \(String(describing: error), privacy: .public)")
            workspace = next
        }
        sync()
        show()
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

    private func end(_ id: TerminalID) throws(TerminalError) {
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

    private func resolve(_ id: TerminalID?) throws(TerminalError) -> TerminalID {
        guard let id else {
            guard let focused = workspace.focusedTerminal else { throw .noTerminal }
            return focused
        }
        guard terminals.status(of: id) != nil else { throw .unknown(id) }
        return id
    }

    private func sync() {
        let focused = workspace.focusedTerminal
        let layout = workspace.layout(of: workspace.selected)
        stack.show(layout, views: layout.terminals.reduce(into: [:]) { views, id in views[id] = terminals.view(of: id) })
        window.title = switch workspace.selected {
        case .scratchpad: "Scratchpad"
        case let .project(id): workspace.project(id)?.name ?? "Scratchpad"
        case let .worktree(path): URL(fileURLWithPath: path).lastPathComponent
        }
        window.subtitle = focused.flatMap { terminals.status(of: $0)?.title } ?? ""
        model.projects = workspace.projects
        model.selected = workspace.selected
        model.missing = Set(workspace.projects.filter { !Folder.exists($0.folder) }.map(\.id))
        model.panes = layout.panes.reduce(into: [:]) { strips, pane in
            let tabs = pane.tabs.map { id in
                let status = terminals.status(of: id)
                return TerminalTab(id: id, title: status?.title ?? "Terminal", hasExited: status?.exitCode != nil)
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
