import CoreGraphics

public struct Workspace: Sendable, Equatable {
    public internal(set) var saved: SavedWorkspace
    private var layouts: [Space: PaneLayout] = [:]
    private var lists: [ProjectID: [Worktree]] = [:]
    private var lastPaneID = 0
    private var lastTerminalID = 0
    private(set) var sessions: [TerminalID: SessionID] = [:]
    private(set) var documents: [TabID: SavedDocument] = [:]
    private var deleting: Set<String> = []
    public var orchestratorFolder: String?

    public init(saved: SavedWorkspace = SavedWorkspace(), layout: SavedLayout = SavedLayout()) {
        self.saved = saved
        install(layout)
        if let id = saved.selectedProject, project(id) == nil {
            self.saved.selectedProject = nil
            self.saved.selectedWorktree = nil
        }
    }

    public var projects: [Project] {
        saved.projects
    }

    /// A saved worktree stays selected only while git lists it for the selected project.
    public var selected: Space {
        if saved.isOrchestratorSelected == true { return .orchestrator }
        if let path = saved.selectedWorktree, let id = saved.selectedProject, project(holding: path) == id {
            return .worktree(path)
        }
        return saved.selectedProject.map(Space.project) ?? .scratchpad
    }

    public var focusedTerminal: TerminalID? {
        layout(of: selected).focusedTerminal
    }

    public func project(_ id: ProjectID) -> Project? {
        saved.projects.first { $0.id == id }
    }

    public func contains(_ space: Space) -> Bool {
        switch space {
        case .orchestrator, .scratchpad: true
        case let .project(id): project(id) != nil
        case let .worktree(path): project(holding: path) != nil
        }
    }

    public func project(of space: Space) -> ProjectID? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): id
        case let .worktree(path): project(holding: path)
        }
    }

    /// The listed worktree that holds the project folder, which is a subfolder of it in a monorepo.
    public func base(of id: ProjectID) -> Worktree? {
        guard let folder = project(id)?.folder else { return nil }
        return lists[id]?
            .filter { folder == $0.path || folder.hasPrefix($0.path + "/") }
            .max { $0.path.count < $1.path.count }
    }

    /// The checkout a space shows. The Scratchpad and the orchestrator have none.
    public func worktree(of space: Space) -> Worktree? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): base(of: id)
        case let .worktree(path): project(holding: path).flatMap { lists[$0]?.first { $0.path == path } }
        }
    }

    public func worktrees(of id: ProjectID) -> [Worktree] {
        let base = base(of: id)?.path
        return (lists[id] ?? []).filter { worktree in
            worktree.path != base && (!worktree.isPrunable || !terminals(in: .worktree(worktree.path)).isEmpty)
        }
    }

    public func targetProject(_ id: ProjectID?) throws(CommandError) -> Project {
        guard let target = id ?? saved.selectedProject else {
            throw .invalidArguments("the \(selected == .orchestrator ? "Orchestrator" : "Scratchpad") is selected, so pass project=N")
        }
        guard let project = project(target) else { throw .invalidArguments("no project \(target.rawValue)") }
        return project
    }

    /// The base is no row, and a worktree that holds a project folder would take that project with it.
    public func deletionTarget(of path: String) throws(CommandError) -> Project {
        guard let id = project(holding: path), let owner = project(id) else { throw .invalidArguments("no worktree with this path") }
        guard !saved.projects.contains(where: { $0.folder == path || $0.folder.hasPrefix(path + "/") }) else {
            throw .invalidArguments("this worktree holds the folder of a project")
        }
        return owner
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
        let target = try targetProject(id).id
        let spaces = [Space.project(target)] + worktrees(of: target).map { Space.worktree($0.path) }.filter { project(of: $0) == target }
        forgetCompanions(at: Set(spaces.compactMap(folder(of:))))
        saved.projects.removeAll { $0.id == target }
        lists[target] = nil
        if saved.selectedProject == target {
            choose(.scratchpad)
        }
        return spaces.flatMap { layouts.removeValue(forKey: $0)?.terminals ?? [] }
    }

    public mutating func select(_ space: Space) throws(CommandError) {
        guard contains(space) else {
            if case .worktree = space { throw .invalidArguments("no worktree with this path") }
            throw .invalidArguments("no project \(space.argument)")
        }
        guard !isDeleting(space) else { throw .invalidArguments("this worktree is being deleted") }
        choose(space)
    }

    /// Without a list, the project is not a git repository. Worktrees that git dropped stay while they hold terminals.
    public mutating func update(_ list: [Worktree]?, of id: ProjectID) {
        guard project(id) != nil else { return }
        let kept = (lists[id] ?? []).filter { old in
            list?.contains { $0.path == old.path } != true && !terminals(in: .worktree(old.path)).isEmpty
        }
        lists[id] = list.map { $0 + kept } ?? (kept.isEmpty ? nil : kept)
        if let path = saved.selectedWorktree, saved.selectedProject == id, project(holding: path) == nil {
            saved.selectedWorktree = nil
        }
    }

    public mutating func attach(_ terminal: TerminalID, to space: Space) {
        try? edit(host(space)) { layout, newPane throws(CommandError) in try layout.open(terminal, newPane: newPane) }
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
        guard try space(holding: pane) != .orchestrator else { return attach(terminal, to: .scratchpad) }
        try edit(space(holding: pane)) { layout, newPane throws(CommandError) in try layout.open(terminal, in: pane, newPane: newPane) }
    }

    public mutating func detach(_ terminal: TerminalID) {
        sessions[terminal] = nil
        documents[terminal] = nil
        guard let space = space(of: terminal) else { return }
        edit(space) { layout, _ in layout.remove(terminal) }
    }

    public mutating func selectTerminal(_ terminal: TerminalID) throws(TerminalError) {
        guard let space = space(of: terminal) else { throw .unknown(terminal) }
        guard !isDeleting(space) else { throw .worktreeDeleting }
        try? edit(space) { layout, _ throws(CommandError) in try layout.select(terminal) }
        choose(space)
    }

    /// Without a pane, splits the focused pane of the selected space.
    public mutating func split(_ pane: PaneID?, side: Side, with terminal: TerminalID) throws(CommandError) {
        let space = try pane.map { pane throws(CommandError) in try space(holding: pane, with: terminal) } ?? selected
        guard space != .orchestrator else { return try landOutsideOrchestrator(terminal) }
        if let other = self.space(of: terminal), other != space {
            throw .invalidArguments("terminal \(terminal.rawValue) is not in the selected space")
        }
        try edit(space) { layout, newPane throws(CommandError) in try layout.split(pane, side: side, with: terminal, newPane: newPane) }
    }

    public mutating func move(_ terminal: TerminalID, to pane: PaneID, index: Int?) throws(CommandError) {
        let space = try space(holding: pane, with: terminal)
        guard self.space(of: terminal) != nil else { throw .invalidArguments("no terminal \(terminal.rawValue)") }
        guard space != .orchestrator else { throw Self.orchestratorOnly }
        try edit(space) { layout, _ throws(CommandError) in try layout.move(terminal, to: pane, index: index) }
    }

    /// The oldest project owns a worktree that several list, so the sidebar order never moves it.
    private func project(holding path: String) -> ProjectID? {
        saved.projects.map(\.id).sorted().first { id in worktrees(of: id).contains { $0.path == path } }
    }

    private mutating func choose(_ space: Space) {
        saved.selectedProject = project(of: space)
        saved.selectedWorktree = if case let .worktree(path) = space { path } else { nil }
        saved.isOrchestratorSelected = space == .orchestrator ? true : nil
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

    mutating func edit<T, Failure: Error>(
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

public extension Workspace {
    /// `index` counts the list without the moved project, and an index past the end appends.
    mutating func move(_ id: ProjectID?, to index: Int) throws(CommandError) {
        let project = try targetProject(id)
        saved.projects.removeAll { $0.id == project.id }
        saved.projects.insert(project, at: min(index, saved.projects.count))
        if self.project(of: selected) != project.id { choose(.project(project.id)) }
    }

    func isDeleting(_ space: Space) -> Bool {
        space.worktreePath.map { deleting.contains($0) } ?? false
    }

    internal func isReachable(_ terminal: TerminalID) -> Bool {
        space(of: terminal).map { !isDeleting($0) } ?? false
    }

    /// A folder that git is removing is no place to be, so the selection moves to its project.
    mutating func beginDeletion(of path: String) throws(CommandError) -> Project {
        let owner = try deletionTarget(of: path)
        guard deleting.insert(path).inserted else { throw .invalidArguments("this worktree is already being deleted") }
        if selected == .worktree(path) { choose(.project(owner.id)) }
        return owner
    }

    mutating func endDeletion(of path: String) {
        deleting.remove(path)
    }
}

public extension Workspace {
    mutating func newTerminal() -> (id: TerminalID, session: SessionID) {
        lastTerminalID += 1
        let id = TerminalID(rawValue: lastTerminalID)
        let session = SessionID.random()
        sessions[id] = session
        return (id, session)
    }

    mutating func newDocument(_ kind: TabKind, at location: String, isPreview: Bool = false) -> TabID {
        lastTerminalID += 1
        let id = TabID(rawValue: lastTerminalID)
        documents[id] = SavedDocument(id: id, kind: kind, location: location, isPreview: isPreview ? true : nil)
        return id
    }

    mutating func retarget(_ id: TabID, to location: String) {
        documents[id]?.location = location
    }

    mutating func keep(_ id: TabID) {
        documents[id]?.isPreview = nil
    }

    func session(of terminal: TerminalID) -> SessionID? {
        sessions[terminal]
    }

    /// Only terminals that sit in a layout are saved, in the order of the spaces and then of their panes and tabs.
    func layout(details: (TerminalID) -> TerminalDetails) -> SavedLayout {
        let spaces = layouts.keys.sorted { order($0) < order($1) }.compactMap { savedSpace($0) }
        let terminals = spaces.flatMap(\.layout.terminals).compactMap { id -> SavedTerminal? in
            guard let session = sessions[id] else { return nil }
            let detail = details(id)
            return SavedTerminal(
                id: id, session: session, folder: detail.folder, title: detail.title, hasExited: detail.hasExited, agent: detail.agent, view: detail.view,
            )
        }
        let documents = spaces.flatMap(\.layout.terminals).compactMap { self.documents[$0] }
        return SavedLayout(lastTerminalID: lastTerminalID, lastPaneID: lastPaneID, spaces: spaces, terminals: terminals, documents: documents)
    }

    private mutating func install(_ saved: SavedLayout) {
        let entries = Dictionary(saved.terminals.map { ($0.id, $0.session) }) { first, _ in first }
        let savedDocuments = Dictionary(saved.documents.filter { entries[$0.id] == nil }.map { ($0.id, $0) }) { first, _ in first }
        var available = Set(entries.keys).union(savedDocuments.keys)
        let targets = saved.spaces.compactMap { space in target(of: space).map { ($0, space.layout) } }
        for (target, layout) in targets.sorted(by: { order($0.0.space) < order($1.0.space) }) where layouts[target.space] == nil {
            guard let restored = layout.restored(claiming: &available) else { continue }
            layouts[target.space] = restored
            if case let .worktree(path) = target.space, let owner = target.owner, lists[owner]?.contains(where: { $0.path == path }) != true {
                lists[owner, default: []].append(Worktree(path: path, head: "", branch: nil, isPrunable: false))
            }
        }
        sessions = entries.filter { !available.contains($0.key) }
        documents = savedDocuments.filter { !available.contains($0.key) }
        lastTerminalID = max(saved.lastTerminalID, (Array(sessions.keys) + Array(documents.keys)).map(\.rawValue).max() ?? 0)
        lastPaneID = max(saved.lastPaneID, layouts.values.flatMap(\.panes).map(\.id.rawValue).max() ?? 0)
    }

    private func target(of space: SavedSpace) -> (space: Space, owner: ProjectID?)? {
        let owner = space.folder.flatMap { folder in saved.projects.first { $0.folder == folder }?.id }
        switch space.kind {
        case .orchestrator: return (.orchestrator, nil)
        case .scratchpad: return (.scratchpad, nil)
        case .project:
            return owner.map { (.project($0), $0) }
        case .worktree:
            guard let owner, let path = space.path else { return nil }
            return (.worktree(path), owner)
        }
    }

    private func savedSpace(_ space: Space) -> SavedSpace? {
        let layout = layout(of: space)
        return switch space {
        case .orchestrator: SavedSpace(kind: .orchestrator, folder: nil, path: nil, layout: layout)
        case .scratchpad: SavedSpace(kind: .scratchpad, folder: nil, path: nil, layout: layout)
        case let .project(id): project(id).map { SavedSpace(kind: .project, folder: $0.folder, path: nil, layout: layout) }
        case let .worktree(path): project(of: space).flatMap(project).map { SavedSpace(kind: .worktree, folder: $0.folder, path: path, layout: layout) }
        }
    }

    private func order(_ space: Space) -> (Int, String) {
        switch space {
        case .orchestrator: (-1, "")
        case .scratchpad: (0, "")
        case let .project(id): (1 + (saved.projects.firstIndex { $0.id == id } ?? 0), "")
        case let .worktree(path): (Int.max, path)
        }
    }
}
