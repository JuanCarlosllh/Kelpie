import Foundation

public struct LayoutRestore: Equatable, Sendable {
    public let layout: SavedLayout
    /// Terminals whose host is gone: the app starts a login shell in their saved folder.
    public let fresh: Set<TerminalID>
}

public extension SavedLayout {
    /// Reconciles the saved layout with the hosts that are running and the projects that exist.
    func restoring(
        running: [SessionRecord],
        projects: [Project],
        home: String,
        documentExists: (SavedDocument) -> Bool,
        folderExists: (String) -> Bool,
    ) -> LayoutRestore {
        withoutActuallyEscaping(folderExists) { exists in
            var reconciler = LayoutReconciler(layout: self, projects: projects, home: home, exists: exists)
            reconciler.keepListed(running: Set(running.map(\.id)), documentExists: documentExists)
            reconciler.adopt(running.sorted { ($0.started, $0.id.rawValue) < ($1.started, $1.id.rawValue) })
            return LayoutRestore(layout: reconciler.layout, fresh: reconciler.fresh)
        }
    }
}

private struct LayoutReconciler {
    var layout: SavedLayout
    let projects: [Project]
    let home: String
    let exists: (String) -> Bool
    var fresh: Set<TerminalID> = []

    /// A document is kept while its kind still finds its location, and an ID that a terminal also claims stays the terminal's.
    mutating func keepListed(running: Set<SessionID>, documentExists: (SavedDocument) -> Bool) {
        var available = Set(layout.terminals.filter { running.contains($0.session) || !$0.hasExited }.map(\.id))
        let terminals = Set(layout.terminals.map(\.id))
        available.formUnion(layout.documents.filter { !terminals.contains($0.id) && documentExists($0) }.map(\.id))
        layout.spaces = layout.spaces.filter(isPresent).compactMap { space in
            space.layout.restored(claiming: &available).map { SavedSpace(kind: space.kind, folder: space.folder, path: space.path, layout: $0) }
        }
        let placed = Dictionary(layout.spaces.flatMap { space in space.layout.terminals.map { ($0, space) } }) { first, _ in first }
        var seen: Set<TerminalID> = []
        layout.terminals = layout.terminals.compactMap { entry in
            guard let space = placed[entry.id], seen.insert(entry.id).inserted else { return nil }
            guard !running.contains(entry.session) else {
                var joined = entry
                joined.agent = nil
                return joined
            }
            fresh.insert(entry.id)
            var restarted = entry
            restarted.folder = startFolder(of: entry, in: space)
            return restarted
        }
        var kept: Set<TabID> = []
        layout.documents = layout.documents.filter { placed[$0.id] != nil && !terminals.contains($0.id) && kept.insert($0.id).inserted }
    }

    mutating func adopt(_ records: [SessionRecord]) {
        for record in records where !layout.terminals.contains(where: { $0.session == record.id }) {
            let id = nextTerminal()
            let title = record.folder.split(separator: "/").last.map(String.init) ?? "/"
            layout.terminals.append(SavedTerminal(id: id, session: record.id, folder: record.folder, title: title, hasExited: false))
            place(id, folder: record.folder)
        }
    }

    private func isPresent(_ space: SavedSpace) -> Bool {
        switch space.kind {
        case .orchestrator, .scratchpad: true
        case .project: owns(space.folder)
        case .worktree: owns(space.folder) && space.path.map(exists) == true
        }
    }

    private func owns(_ folder: String?) -> Bool {
        projects.contains { $0.folder == folder }
    }

    private func startFolder(of entry: SavedTerminal, in space: SavedSpace) -> String {
        if exists(entry.folder) { return entry.folder }
        let base = switch space.kind {
        case .orchestrator, .scratchpad: home
        case .project: space.folder ?? home
        case .worktree: space.path ?? home
        }
        return exists(base) ? base : home
    }

    private mutating func place(_ id: TerminalID, folder: String) {
        let target = destination(for: folder)
        if let index = layout.spaces.firstIndex(where: { $0.kind == target.kind && $0.folder == target.folder && $0.path == target.path }) {
            let space = layout.spaces[index]
            layout.spaces[index] = SavedSpace(kind: space.kind, folder: space.folder, path: space.path, layout: adding(id, to: space.layout))
        } else {
            layout.spaces.append(SavedSpace(kind: target.kind, folder: target.folder, path: target.path, layout: adding(id, to: target.layout)))
        }
    }

    private func destination(for folder: String) -> SavedSpace {
        if owns(folder) { return SavedSpace(kind: .project, folder: folder, path: nil, layout: PaneLayout()) }
        if let worktree = layout.spaces.first(where: { $0.kind == .worktree && $0.path == folder }) { return worktree }
        return SavedSpace(kind: .scratchpad, folder: nil, path: nil, layout: PaneLayout())
    }

    /// The new tab goes last in the focused pane and leaves the selected tab alone.
    private mutating func adding(_ id: TerminalID, to layout: PaneLayout) -> PaneLayout {
        guard let root = layout.root, let focused = layout.focused else {
            let pane = nextPane()
            return PaneLayout(root: .pane(Pane(id: pane, terminal: id)), focused: pane)
        }
        let grown = root.replacing(focused) { .pane(Pane(id: $0.id, tabs: $0.tabs + [id], selected: $0.selected)) }
        return PaneLayout(root: grown, focused: focused, zoomed: layout.zoomed)
    }

    private mutating func nextTerminal() -> TerminalID {
        let used = layout.terminals.map(\.id.rawValue) + layout.documents.map(\.id.rawValue)
        layout.lastTerminalID = max(layout.lastTerminalID, used.max() ?? 0) + 1
        return TerminalID(rawValue: layout.lastTerminalID)
    }

    private mutating func nextPane() -> PaneID {
        layout.lastPaneID = max(layout.lastPaneID, layout.spaces.flatMap(\.layout.panes).map(\.id.rawValue).max() ?? 0) + 1
        return PaneID(rawValue: layout.lastPaneID)
    }
}
