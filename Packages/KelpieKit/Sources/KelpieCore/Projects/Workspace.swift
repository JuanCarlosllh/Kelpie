public struct Workspace: Sendable, Equatable {
    public private(set) var saved: SavedWorkspace
    private var tabs: [Space: [TerminalID]] = [:]
    private var selectedTabs: [Space: TerminalID] = [:]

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
        selectedTabs[selected]
    }

    public func project(_ id: ProjectID) -> Project? {
        saved.projects.first { $0.id == id }
    }

    public func contains(_ space: Space) -> Bool {
        switch space {
        case .scratchpad: true
        case let .project(id): project(id) != nil
        }
    }

    public func terminals(in space: Space) -> [TerminalID] {
        tabs[space] ?? []
    }

    public func selectedTerminal(in space: Space) -> TerminalID? {
        selectedTabs[space]
    }

    public func space(of terminal: TerminalID) -> Space? {
        tabs.first { $0.value.contains(terminal) }?.key
    }

    public func startFolder(of space: Space, home: String) -> String {
        switch space {
        case .scratchpad: home
        case let .project(id): project(id)?.folder ?? home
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
        selectedTabs[.project(target)] = nil
        return tabs.removeValue(forKey: .project(target)) ?? []
    }

    public mutating func select(_ space: Space) throws(CommandError) {
        guard contains(space) else { throw .invalidArguments("no project \(space.argument)") }
        saved.selectedProject = space.projectID
    }

    public mutating func attach(_ terminal: TerminalID, to space: Space) {
        tabs[space, default: []].append(terminal)
        selectedTabs[space] = terminal
    }

    public mutating func detach(_ terminal: TerminalID) {
        guard let space = space(of: terminal), var siblings = tabs[space], let index = siblings.firstIndex(of: terminal) else { return }
        siblings.remove(at: index)
        tabs[space] = siblings.isEmpty ? nil : siblings
        if selectedTabs[space] == terminal {
            selectedTabs[space] = siblings.isEmpty ? nil : siblings[min(index, siblings.count - 1)]
        }
    }

    public mutating func selectTerminal(_ terminal: TerminalID) throws(TerminalError) {
        guard let space = space(of: terminal) else { throw .unknown(terminal) }
        selectedTabs[space] = terminal
        saved.selectedProject = space.projectID
    }
}
