import AppKit
import KelpieCore

/// Fills the gap between two panes, draws the line in its centre and takes the drag.
/// It is a control so its part in the title row resizes panes instead of moving the window, as `WindowDragView` explains.
final class DividerView: NSControl {
    var divider: SplitDivider? {
        didSet {
            guard oldValue?.direction != divider?.direction else { return }
            window?.invalidateCursorRects(for: self)
            needsDisplay = true
        }
    }

    var onDrag: ((SplitDivider, Double) -> Void)?
    var onDoubleClick: (() -> Void)?

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func draw(_: NSRect) {
        guard let divider else { return }
        let line = divider.direction == .right
            ? NSRect(x: bounds.midX - 0.5, y: bounds.minY, width: 1, height: bounds.height)
            : NSRect(x: bounds.minX, y: bounds.midY - 0.5, width: bounds.width, height: 1)
        NSColor.tertiaryLabelColor.setFill()
        backingAlignedRect(line, options: .alignAllEdgesNearest).fill()
    }

    override func resetCursorRects() {
        guard let divider else { return }
        addCursorRect(bounds, cursor: divider.direction == .right ? .resizeLeftRight : .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onDoubleClick?() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let divider, let superview else { return }
        onDrag?(divider, divider.ratio(at: superview.convert(event.locationInWindow, from: nil)))
    }
}
