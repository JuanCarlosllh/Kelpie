import KelpieCore

/// The worktrees that Command-click and Shift-click mark apart from the selected space, so one command deletes them all.
struct SidebarSelection: Equatable {
    private(set) var paths: Set<String> = []
    private var anchor: Space?

    var isEmpty: Bool {
        paths.isEmpty
    }

    /// Only shown rows count, so a deletion never takes a worktree that a fold or a sort has hidden.
    func marked(in rows: [SidebarRow]) -> [String] {
        rows.compactMap(\.markablePath).filter(paths.contains)
    }

    mutating func toggle(_ path: String, selected: Space) {
        if paths.isEmpty, let current = selected.worktreePath, current != path { paths.insert(current) }
        if paths.remove(path) == nil { paths.insert(path) }
        anchor = .worktree(path)
    }

    /// The range starts at the last toggled worktree, or at the selected space as Finder starts at the selected file.
    mutating func extend(to path: String, selected: Space, in rows: [SidebarRow]) {
        let origin = anchor ?? selected
        guard let start = rows.firstIndex(where: { $0.space == origin }),
              let end = rows.firstIndex(where: { $0.space == .worktree(path) })
        else {
            paths.insert(path)
            anchor = .worktree(path)
            return
        }
        paths.formUnion(rows[min(start, end) ... max(start, end)].compactMap(\.markablePath))
        anchor = origin
    }

    mutating func clear() {
        paths = []
        anchor = nil
    }
}

extension SidebarRow {
    var markablePath: String? {
        if case let .worktree(row) = self, !row.isDeleting { row.path } else { nil }
    }
}

extension WorkspaceModel {
    func mark(_ path: String, extending: Bool, in rows: [SidebarRow]) {
        if extending {
            sidebarSelection.extend(to: path, selected: selected, in: rows)
        } else {
            sidebarSelection.toggle(path, selected: selected)
        }
    }

    /// Command-Delete takes the marked worktrees, or the selected one when none is marked.
    func deletionTargets(in rows: [SidebarRow]) -> [String] {
        let marked = sidebarSelection.marked(in: rows)
        guard marked.isEmpty else { return marked }
        return rows.first { $0.space == selected }?.markablePath.map { [$0] } ?? []
    }
}
