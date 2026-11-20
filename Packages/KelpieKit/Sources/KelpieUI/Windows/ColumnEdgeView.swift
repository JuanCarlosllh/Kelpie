import AppKit

/// The inner edge of the worker column. It draws the separator on the column's side and takes the drag that resizes the column.
final class ColumnEdgeView: NSView {
    static let width = 6.0

    var onDrag: ((CGPoint) -> Void)?
    private var line = CGRectEdge.maxXEdge

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    func place(along inner: CGRectEdge, of column: CGRect) {
        line = inner
        frame = backingAlignedRect(column.divided(atDistance: Self.width, from: inner).slice, options: .alignAllEdgesNearest)
        isHidden = false
        needsDisplay = true
    }

    override func draw(_: NSRect) {
        NSColor.separatorColor.setFill()
        backingAlignedRect(bounds.divided(atDistance: 1, from: line).slice, options: .alignAllEdgesNearest).fill()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func mouseDown(with _: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        guard let superview else { return }
        onDrag?(superview.convert(event.locationInWindow, from: nil))
    }
}
