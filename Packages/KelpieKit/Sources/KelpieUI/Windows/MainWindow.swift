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
    private let stack = TerminalStack()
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
        let host = NSHostingController(rootView: MainView(model: model, stack: stack))
        host.sceneBridgingOptions = [.toolbars]
        window = NSWindow(contentViewController: host)
        window.setContentSize(NSSize(width: 1100, height: 720))
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.center()
        terminals.onChange = { [weak self] _ in self?.sync() }
        terminals.onCloseRequest = { [weak self] id in try? self?.close(id) }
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
        let spaces = [Space.scratchpad] + workspace.projects.map { Space.project($0.id) }
        let terminalSnapshots = spaces.flatMap { space in
            let layout = workspace.layout(of: space)
            return layout.terminals.compactMap { id -> TerminalSnapshot? in
                guard let status = terminals.status(of: id) else { return nil }
                return TerminalSnapshot(
                    id: id,
                    project: space.projectID,
                    title: status.title,
                    workingDirectory: status.workingDirectory,
                    exitCode: status.exitCode,
                    isFocused: id == focused,
                    pane: layout.pane(of: id)?.id,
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
            selectedProject: workspace.selected.projectID,
            terminals: terminalSnapshots,
            layouts: spaces.map { LayoutSnapshot(space: $0, layout: workspace.layout(of: $0)) },
        )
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
        stack.select(focused.flatMap(terminals.view(of:)))
        window.title = switch workspace.selected {
        case .scratchpad: "Scratchpad"
        case let .project(id): workspace.project(id)?.name ?? "Scratchpad"
        }
        window.subtitle = focused.flatMap { terminals.status(of: $0)?.title } ?? ""
        model.projects = workspace.projects
        model.selected = workspace.selected
        model.missing = Set(workspace.projects.filter { !Folder.exists($0.folder) }.map(\.id))
        model.tabs = workspace.terminals(in: workspace.selected).map { id in
            let status = terminals.status(of: id)
            return TerminalTab(id: id, title: status?.title ?? "Terminal", hasExited: status?.exitCode != nil)
        }
        model.selectedTab = focused
    }
}

extension MainWindow: TerminalHosting {
    public func open(_ launch: TerminalLaunch) async throws(TerminalError) -> TerminalID {
        let space = workspace.selected
        let terminal = try await terminals.open(launch) { () throws(TerminalError) in
            guard workspace.contains(space) else { throw .spaceRemoved }
        }
        workspace.attach(terminal.id, to: space)
        stack.add(terminal.view)
        sync()
        show()
        return terminal.id
    }

    public func close(_ id: TerminalID?) throws(TerminalError) {
        try end(resolve(id))
        sync()
    }

    public func text(of id: TerminalID?) throws(TerminalError) -> String {
        try terminals.text(of: resolve(id))
    }
}
