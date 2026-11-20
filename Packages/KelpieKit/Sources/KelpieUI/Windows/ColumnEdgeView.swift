import AppKit

/// The inner edge of the worker column, in a strip no other view covers. It draws the separator and takes the drag that resizes the column.
/// A terminal under it would set its text pointer in the same place, and AppKit gives no order between overlapping cursor rects.
final class ColumnEdgeView: NSView {
    static let width = 6.0

    var onDrag: ((CGPoint) -> Void)?
    private(set) var directions: NSHorizontalDirection.Set = [.left, .right]
    private var line = CGRectEdge.maxXEdge

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    /// `directions` holds the ways the column can still go, so the pointer shows only those, as the sidebar's divider does.
    func place(along inner: CGRectEdge, of column: CGRect, directions: NSHorizontalDirection.Set) {
        line = inner
        frame = backingAlignedRect(column.divided(atDistance: Self.width, from: inner).slice, options: .alignAllEdgesNearest)
        isHidden = false
        needsDisplay = true
        guard directions != self.directions else { return }
        self.directions = directions
        window?.invalidateCursorRects(for: self)
    }

    override func draw(_: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        backingAlignedRect(bounds.divided(atDistance: 1, from: line).slice, options: .alignAllEdgesNearest).fill()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .columnResize(directions: directions.isEmpty ? [.left, .right] : directions))
    }

    override func mouseDown(with _: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        guard let superview else { return }
        onDrag?(superview.convert(event.locationInWindow, from: nil))
    }
}
