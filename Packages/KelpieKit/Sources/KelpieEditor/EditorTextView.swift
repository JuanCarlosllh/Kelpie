import AppKit

/// AppKit gives a drag to the deepest view registered for one of its types, and never to an enclosing one, so the text passes on the drags that its host takes.
final class EditorTextView: NSTextView {
    private weak var host: NSView?

    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        host = (enclosingScrollView as? EditorView)?.dragHost(for: info.draggingPasteboard.types ?? [])
        return host?.draggingEntered(info) ?? super.draggingEntered(info)
    }

    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        host?.draggingUpdated(info) ?? super.draggingUpdated(info)
    }

    override func draggingExited(_ info: NSDraggingInfo?) {
        guard let host else { return super.draggingExited(info) }
        host.draggingExited(info)
        self.host = nil
    }

    override func prepareForDragOperation(_ info: NSDraggingInfo) -> Bool {
        host != nil || super.prepareForDragOperation(info)
    }

    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        guard let host else { return super.performDragOperation(info) }
        self.host = nil
        return host.performDragOperation(info)
    }

    override func concludeDragOperation(_ info: NSDraggingInfo?) {
        if host == nil { super.concludeDragOperation(info) }
    }
}
