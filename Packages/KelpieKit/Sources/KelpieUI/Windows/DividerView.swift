import AppKit
import KelpieCore

final class DividerView: NSView {
    static let reach = 3.0

    var divider: SplitDivider? {
        didSet {
            if oldValue?.direction != divider?.direction { window?.invalidateCursorRects(for: self) }
        }
    }

    var onDrag: ((SplitDivider, Double) -> Void)?
    var onDoubleClick: (() -> Void)?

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

extension SplitDivider {
    var hitRect: CGRect {
        direction == .right ? line.insetBy(dx: -DividerView.reach, dy: 0) : line.insetBy(dx: 0, dy: -DividerView.reach)
    }
}
