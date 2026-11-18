public extension Workspace {
    func document(_ id: TabID) -> SavedDocument? {
        documents[id]
    }

    /// Opening a location again selects its tab, so at most one tab holds it.
    func tab(_ kind: TabKind, at location: String) -> TabID? {
        documents.values.first { $0.kind == kind && $0.location == location }?.id
    }

    /// The checkout a space's diffs read: the worktree itself, or the base checkout of a project.
    func reviewRoot(of space: Space) -> String? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .worktree(path): path
        case let .project(id): base(of: id)?.path
        }
    }

    /// The space's review of the scope, while a pane shows it.
    func shownReview(_ scope: DiffScope, in space: Space) -> TabID? {
        guard let root = reviewRoot(of: space), let id = tab(.diff, at: DiffTarget(root: root, scope: scope).location) else { return nil }
        return layout(of: space).panes.contains { $0.selected == id } ? id : nil
    }

    func preview(of kind: TabKind, in space: Space) -> TabID? {
        layout(of: space).terminals.first { document($0)?.kind == kind && document($0)?.isPreview == true }
    }

    /// The pane of a tab of the same kind, the preview's first, else a new pane right of `splitting` or the focused one. The keys stay where they are.
    mutating func openForReview(_ id: TabID, in space: Space, splitting source: PaneID? = nil) throws(CommandError) {
        let kind = document(id)?.kind
        let current = layout(of: space)
        let tabs = current.terminals.filter { $0 != id && document($0)?.kind == kind }
        let target = (preview(of: kind ?? .diff, in: space).map { [$0] } ?? []) + tabs
        let pane = target.compactMap { current.pane(of: $0)?.id }.first
        try edit(space) { layout, newPane throws(CommandError) in
            let focus = layout.focused
            if let pane {
                try layout.open(id, in: pane, newPane: newPane)
            } else if layout.root == nil {
                try layout.open(id, newPane: newPane)
            } else {
                try layout.split(source, side: .right, with: id, newPane: newPane)
            }
            if let focus { layout.moveFocus(to: focus) }
        }
    }

    /// A browser that a terminal link opens lands as a review would, beside that terminal.
    mutating func openBrowser(_ id: TabID, beside terminal: TabID) throws(CommandError) {
        guard let space = space(of: terminal) else { throw .invalidArguments("no tab \(terminal.rawValue)") }
        guard space != .orchestrator else { return attach(id, to: .scratchpad) }
        try openForReview(id, in: space, splitting: layout(of: space).pane(of: terminal)?.id)
    }

    /// Selects the tab in its pane and leaves the keys where they are.
    mutating func reveal(_ id: TabID) throws(CommandError) {
        guard let space = space(of: id) else { throw .invalidArguments("no tab \(id.rawValue)") }
        try edit(space) { layout, _ throws(CommandError) in
            let focus = layout.focused
            try layout.select(id)
            if let focus { layout.moveFocus(to: focus) }
        }
    }

    /// Layouts saved before reviews named one file per diff tab. Each becomes its scope's review, and the file it named
    /// is where it scrolls. Copies of one review collapse into the oldest tab, which stays kept if any copy was.
    mutating func migrateReviews() -> [TabID: String] {
        var first: [String: TabID] = [:]
        var files: [TabID: String] = [:]
        for id in documents.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            guard let document = documents[id], document.kind == .diff, let (target, file) = DiffTarget.parse(document.location) else { continue }
            if let kept = first[target.location] {
                if document.isPreview != true { keep(kept) }
                detach(id)
                continue
            }
            first[target.location] = id
            guard target.location != document.location else { continue }
            retarget(id, to: target.location)
            files[id] = file
        }
        return files
    }

    /// The longest worktree that holds the path, then the deepest project folder, then the Scratchpad.
    func space(containing path: String) -> Space {
        let holds = { (folder: String) in path == folder || path.hasPrefix(folder + "/") }
        if let worktree = projects.flatMap({ worktrees(of: $0.id) }).map(\.path).filter(holds).max(by: { $0.count < $1.count }) {
            return .worktree(worktree)
        }
        let project = projects.filter { holds($0.folder) }.max { $0.folder.count < $1.folder.count }
        return project.map { .project($0.id) } ?? .scratchpad
    }
}
