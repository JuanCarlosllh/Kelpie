import AppKit
import KelpieCore

enum AwaitedRow {
    case rename(String)
    case selection([String], awaiting: [String])
}

extension FileOutline.Coordinator {
    var selectedEntries: [FolderEntry] {
        guard let outline else { return [] }
        return outline.selectedRowIndexes.compactMap { entry(atRow: $0, in: outline) }
    }

    func outlineViewSelectionDidChange(_: Notification) {
        model.selectedFiles = selectedEntries
    }

    /// Paths the list does not show are left out.
    func select(_ paths: [String]) {
        guard let outline else { return }
        let rows = IndexSet(paths.map { row(of: $0, in: outline) }.filter { $0 >= 0 })
        outline.selectRowIndexes(rows, byExtendingSelection: false)
        rows.first.map(outline.scrollRowToVisible)
    }

    /// Entries that already sat in the target show before the reload, so only the moved ones tell that it arrived.
    func selectMoved(_ paths: [String], awaiting moved: [String]) {
        guard !moved.isEmpty else { return select(paths) }
        selectOnceShown(paths, awaiting: moved)
    }

    func selectOnceShown(_ paths: [String], awaiting: [String]) {
        awaitedRow = .selection(paths, awaiting: awaiting)
        showAwaitedRow()
    }

    /// The first awaited row to show ends the wait, so a hidden entry never blocks the rest.
    func showAwaitedRow() {
        guard renaming == nil, let awaited = awaitedRow, let outline else { return }
        switch awaited {
        case let .rename(path):
            let row = row(of: path, in: outline)
            guard row >= 0 else { return }
            awaitedRow = nil
            select([path])
            editName(ofRow: row, in: outline)
        case let .selection(paths, awaiting):
            guard awaiting.contains(where: { row(of: $0, in: outline) >= 0 }) else { return }
            awaitedRow = nil
            select(paths)
        }
    }
}
