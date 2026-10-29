import CoreGraphics

public struct Workspace: Sendable, Equatable {
    public private(set) var saved: SavedWorkspace
    private var layouts: [Space: PaneLayout] = [:]
    private var lastPaneID = 0

    public init(saved: SavedWorkspace = SavedWorkspace()) {
        self.saved = saved
        if let id = saved.selectedProject, project(id) == nil {
            self.saved.selectedProject = nil
        }
    }

    public var projects: [Project] {
        saved.projects
    }

    public var selected: Space {
        saved.selectedProject.map(Space.project) ?? .scratchpad
    }

    public var focusedTerminal: TerminalID? {
        layout(of: selected).focusedTerminal
    }

    public func project(_ id: ProjectID) -> Project? {
        saved.projects.first { $0.id == id }
    }

    public func contains(_ space: Space) -> Bool {
        switch space {
        case .scratchpad: true
        case let .project(id): project(id) != nil
        case .worktree: false
        }
    }

    public func layout(of space: Space) -> PaneLayout {
        layouts[space] ?? PaneLayout()
    }

    public func terminals(in space: Space) -> [TerminalID] {
        layout(of: space).terminals
    }

    public func selectedTerminal(in space: Space) -> TerminalID? {
        layout(of: space).focusedTerminal
    }

    public func space(of terminal: TerminalID) -> Space? {
        layouts.first { $0.value.pane(of: terminal) != nil }?.key
    }

    public func space(of pane: PaneID) -> Space? {
        layouts.first { $0.value.pane(pane) != nil }?.key
    }

    public func startFolder(of space: Space, home: String) -> String {
        switch space {
        case .scratchpad: home
        case let .project(id): project(id)?.folder ?? home
        case let .worktree(path): path
        }
    }

    @discardableResult
    public mutating func add(folder: String) -> ProjectID {
        if let existing = saved.projects.first(where: { $0.folder == folder }) {
            saved.selectedProject = existing.id
            return existing.id
        }
        saved.lastProjectID += 1
        let id = ProjectID(rawValue: saved.lastProjectID)
        let name = folder.split(separator: "/").last.map(String.init) ?? "/"
        saved.projects.append(Project(id: id, name: name, folder: folder))
        saved.selectedProject = id
        return id
    }

    public mutating func remove(_ id: ProjectID?) throws(CommandError) -> [TerminalID] {
        guard let target = id ?? saved.selectedProject else {
            throw .invalidArguments("the Scratchpad is selected, so pass project=N")
        }
        guard project(target) != nil else { throw .invalidArguments("no project \(target.rawValue)") }
        saved.projects.removeAll { $0.id == target }
        if saved.selectedProject == target {
            saved.selectedProject = nil
        }
        return layouts.removeValue(forKey: .project(target))?.terminals ?? []
    }

    public mutating func select(_ space: Space) throws(CommandError) {
        guard contains(space) else { throw .invalidArguments("no project \(space.argument)") }
        saved.selectedProject = space.projectID
    }

    public mutating func attach(_ terminal: TerminalID, to space: Space) {
        try? edit(space) { layout, newPane throws(CommandError) in try layout.open(terminal, newPane: newPane) }
    }

    public mutating func focus(_ target: FocusTarget) {
        edit(selected) { layout, _ in layout.focus(target) }
    }

    public mutating func selectTab(offset: Int) {
        edit(selected) { layout, _ in layout.selectTab(offset: offset) }
    }

    public mutating func equalize() {
        edit(selected) { layout, _ in layout.equalize() }
    }

    public mutating func toggleZoom(_ pane: PaneID?) throws(CommandError) {
        try edit(space(for: pane)) { layout, _ throws(CommandError) in try layout.toggleZoom(pane) }
    }

    public mutating func resize(_ pane: PaneID?, toward side: Side, points: Double, in bounds: CGRect) throws(CommandError) {
        try edit(space(for: pane)) { layout, _ throws(CommandError) in try layout.resize(pane, toward: side, points: points, in: bounds) }
    }

    public mutating func resize(_ pane: PaneID?, toward side: Side, ratio: Double) throws(CommandError) {
        try edit(space(for: pane)) { layout, _ throws(CommandError) in try layout.resize(pane, toward: side, ratio: ratio) }
    }

    public mutating func open(_ terminal: TerminalID, in pane: PaneID) throws(CommandError) {
        try edit(space(holding: pane)) { layout, newPane throws(CommandError) in try layout.open(terminal, in: pane, newPane: newPane) }
    }

    public mutating func detach(_ terminal: TerminalID) {
        guard let space = space(of: terminal) else { return }
        edit(space) { layout, _ in layout.remove(terminal) }
    }

    public mutating func selectTerminal(_ terminal: TerminalID) throws(TerminalError) {
        guard let space = space(of: terminal) else { throw .unknown(terminal) }
        try? edit(space) { layout, _ throws(CommandError) in try layout.select(terminal) }
        saved.selectedProject = space.projectID
    }

    /// Without a pane, splits the focused pane of the selected space.
    public mutating func split(_ pane: PaneID?, side: Side, with terminal: TerminalID) throws(CommandError) {
        let space = try pane.map { pane throws(CommandError) in try space(holding: pane, with: terminal) } ?? selected
        if let other = self.space(of: terminal), other != space {
            throw .invalidArguments("terminal \(terminal.rawValue) is not in the selected space")
        }
        try edit(space) { layout, newPane throws(CommandError) in try layout.split(pane, side: side, with: terminal, newPane: newPane) }
    }

    public mutating func move(_ terminal: TerminalID, to pane: PaneID, index: Int?) throws(CommandError) {
        let space = try space(holding: pane, with: terminal)
        guard self.space(of: terminal) != nil else { throw .invalidArguments("no terminal \(terminal.rawValue)") }
        try edit(space) { layout, _ throws(CommandError) in try layout.move(terminal, to: pane, index: index) }
    }

    private func space(for pane: PaneID?) throws(CommandError) -> Space {
        guard let pane else { return selected }
        return try space(holding: pane)
    }

    private func space(holding pane: PaneID) throws(CommandError) -> Space {
        guard let space = space(of: pane) else { throw .invalidArguments("no pane \(pane.rawValue)") }
        return space
    }

    private func space(holding pane: PaneID, with terminal: TerminalID) throws(CommandError) -> Space {
        let space = try space(holding: pane)
        if let other = self.space(of: terminal), other != space {
            throw .invalidArguments("terminal \(terminal.rawValue) and pane \(pane.rawValue) are in different spaces")
        }
        return space
    }

    private mutating func edit<T, Failure: Error>(
        _ space: Space,
        _ body: (inout PaneLayout, () -> PaneID) throws(Failure) -> T,
    ) throws(Failure) -> T {
        var layout = layout(of: space)
        let result = try body(&layout) {
            lastPaneID += 1
            return PaneID(rawValue: lastPaneID)
        }
        layouts[space] = layout.root == nil ? nil : layout
        return result
    }
}
