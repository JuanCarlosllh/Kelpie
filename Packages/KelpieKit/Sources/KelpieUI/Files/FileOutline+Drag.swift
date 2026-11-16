import AppKit
import KelpieCore

extension FileOutline {
    /// Another app only ever copies, so dragging out never takes a file out of the project.
    static func allowDragging(_ outline: NSOutlineView) {
        outline.registerForDraggedTypes([.fileURL])
        outline.setDraggingSourceOperationMask(.move, forLocal: true)
        outline.setDraggingSourceOperationMask(.copy, forLocal: false)
    }
}

/// Rows drag out as files, and a drop of the outline's own rows moves them into the folder that the drop rule picks.
extension FileOutline.Coordinator {
    func outlineView(_ outline: NSOutlineView, pasteboardWriterForItem item: Any) -> (any NSPasteboardWriting)? {
        entry(atRow: outline.row(forItem: item), in: outline).map { URL(filePath: $0.path) as NSURL }
    }

    func outlineView(_ outline: NSOutlineView, draggingSession _: NSDraggingSession, willBeginAt _: NSPoint, forItems _: [Any]) {
        dragBegan(in: outline)
    }

    func outlineView(_ outline: NSOutlineView, draggingSession _: NSDraggingSession, endedAt _: NSPoint, operation _: NSDragOperation) {
        dragEnded(in: outline)
    }

    /// The rows' pointing hand would stay on through the drag, so the window shows AppKit's drag cursors instead.
    func dragBegan(in outline: NSOutlineView) {
        isDragging = true
        outline.window?.disableCursorRects()
        NSCursor.arrow.set()
    }

    func dragEnded(in outline: NSOutlineView) {
        isDragging = false
        outline.window?.enableCursorRects()
        outline.window?.invalidateCursorRects(for: outline)
    }

    func outlineView(_ outline: NSOutlineView, validateDrop info: any NSDraggingInfo, proposedItem item: Any?, proposedChildIndex _: Int) -> NSDragOperation {
        guard let move = move(of: info, onto: item, in: outline) else { return [] }
        let row = row(of: move.folder, in: outline)
        outline.setDropItem(row >= 0 ? outline.item(atRow: row) : nil, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return .move
    }

    func outlineView(_ outline: NSOutlineView, acceptDrop info: any NSDraggingInfo, item: Any?, childIndex _: Int) -> Bool {
        guard let move = move(of: info, onto: item, in: outline) else { return false }
        model.run(.moveFiles, ["paths": FilePaths.listing(move.paths), "into": move.folder])
        return true
    }

    /// A position between rows proposes the folder that holds it, so every proposal names the row that receives.
    private func move(of info: any NSDraggingInfo, onto item: Any?, in outline: NSOutlineView) -> (paths: [String], folder: String)? {
        guard info.draggingSource as? NSOutlineView === outline, let root = tree.root else { return nil }
        let row = item.flatMap { entry(atRow: outline.row(forItem: $0), in: outline) }
        guard item == nil || row != nil else { return nil }
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        let paths = urls.map(\.path)
        guard !paths.isEmpty, case let .move(folder) = FileDrop(dragging: paths, onto: row, root: root) else { return nil }
        return (paths, folder)
    }
}
