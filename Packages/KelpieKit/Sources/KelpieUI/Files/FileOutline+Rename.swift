import AppKit
import KelpieCore

struct FileRename {
    let entry: FolderEntry
    let field: NSTextField
    let fill: NSLayoutConstraint
    let lineBreakMode: NSLineBreakMode
}

struct AwaitedRow {
    let path: String
    let renames: Bool
}

/// A row's name is editable only while it is renamed, so Return on any other row still opens it.
extension FileOutline.Coordinator: NSTextFieldDelegate {
    /// Waits for the row when a reload has yet to show it, as for an entry just created.
    func beginRename(of path: String) {
        if let field = renaming?.field { finishRename(as: field.currentEditor()?.string ?? field.stringValue) }
        awaitedRow = AwaitedRow(path: path, renames: true)
        showAwaitedRow()
    }

    /// The outline keeps its selection by row, and a renamed entry comes back as a new row.
    func followRename(of old: String, to new: String) {
        guard let outline, outline.item(atRow: outline.selectedRow) as? String == old else { return }
        awaitedRow = AwaitedRow(path: new, renames: false)
        showAwaitedRow()
    }

    /// The outline selects one row for now, so the first moved row stands for the move.
    func selectMovedRows(_ paths: [String]) {
        guard let first = paths.first else { return }
        awaitedRow = AwaitedRow(path: first, renames: false)
        showAwaitedRow()
    }

    func showAwaitedRow() {
        guard renaming == nil, let awaited = awaitedRow, let outline else { return }
        let row = row(of: awaited.path, in: outline)
        guard row >= 0 else { return }
        awaitedRow = nil
        outline.selectRowIndexes([row], byExtendingSelection: false)
        outline.scrollRowToVisible(row)
        if awaited.renames { editName(ofRow: row, in: outline) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard control === renaming?.field else { return false }
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finishRename(as: textView.string)
        case #selector(NSResponder.cancelOperation(_:)): finishRename(as: nil)
        default: return false
        }
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === renaming?.field else { return }
        finishRename(as: field.stringValue)
    }

    private func editName(ofRow row: Int, in outline: NSOutlineView) {
        guard let entry = entry(atRow: row, in: outline),
              let cell = outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView,
              let field = cell.textField else { return }
        let fill = field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2)
        renaming = FileRename(entry: entry, field: field, fill: fill, lineBreakMode: field.lineBreakMode)
        fill.isActive = true
        field.isEditable = true
        field.cell?.isScrollable = true
        field.delegate = self
        guard outline.window?.makeFirstResponder(field) == true else { return finishRename(as: nil) }
        let stem = FileNames.stem(of: entry.name, isFolder: entry.isFolder)
        field.currentEditor()?.selectedRange = NSRange(location: 0, length: (stem as NSString).length)
    }

    private func finishRename(as name: String?) {
        guard let renaming else { return }
        self.renaming = nil
        let field = renaming.field
        if field.currentEditor() != nil, let outline { outline.window?.makeFirstResponder(outline) }
        renaming.fill.isActive = false
        field.isEditable = false
        field.isSelectable = false
        field.cell?.isScrollable = false
        field.lineBreakMode = renaming.lineBreakMode
        field.stringValue = renaming.entry.name
        if let name, name != renaming.entry.name {
            model.run(.renameFile, ["path": renaming.entry.path, "name": name])
        }
        if let tree = deferredTree, let outline {
            deferredTree = nil
            update(tree, in: outline)
        }
        showAwaitedRow()
    }
}
