import AppKit

/// What an inspector outline does with Return and Escape.
@MainActor
protocol OutlineKeys: AnyObject {
    func activate(row: Int, in outline: NSOutlineView)
    func activateSelection(in outline: NSOutlineView)
    func leave()
}

extension OutlineKeys {
    func activateSelection(in outline: NSOutlineView) {
        activate(row: outline.selectedRow, in: outline)
    }
}

/// Return activates the selected row and Escape gives the keys back to the focused tab.
/// The rows show the pointing hand and the hover fill of the sidebar rows.
class InspectorOutlineView: NSOutlineView {
    private static let returnKey: UInt16 = 36
    private static let enterKey: UInt16 = 76
    private static let escapeKey: UInt16 = 53

    weak var keys: (any OutlineKeys)?
    private var hoverArea: NSTrackingArea?

    private(set) var hoveredRow = -1 {
        didSet {
            guard hoveredRow != oldValue else { return }
            for row in [oldValue, hoveredRow] where (0 ..< numberOfRows).contains(row) {
                rowView(atRow: row, makeIfNecessary: false)?.needsDisplay = true
            }
        }
    }

    var clickableRect: NSRect {
        numberOfRows > 0 ? rect(ofRow: 0).union(rect(ofRow: numberOfRows - 1)) : .zero
    }

    /// The arrow opens and closes its folder by itself, and the second click of a double click would undo the first.
    func activatedRow(clickAt locationInWindow: NSPoint, clickCount: Int) -> Int? {
        let point = convert(locationInWindow, from: nil)
        let row = row(at: point)
        guard clickCount == 1, row >= 0, !frameOfOutlineCell(atRow: row).contains(point) else { return nil }
        return row
    }

    func hover(at locationInWindow: NSPoint) {
        let point = convert(locationInWindow, from: nil)
        hoveredRow = visibleRect.contains(point) ? row(at: point) : -1
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        hover(at: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea { hoveredRow = -1 }
    }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        hover(at: event.locationInWindow)
    }

    /// The outline tiles itself whenever its rows change, so the hand follows the rows.
    override func tile() {
        super.tile()
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(clickableRect, cursor: .pointingHand)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case Self.returnKey, Self.enterKey: keys?.activateSelection(in: self)
        case Self.escapeKey: keys?.leave()
        default: super.keyDown(with: event)
        }
    }
}

final class FileRowView: NSTableRowView {
    var showsHover: Bool {
        guard !isSelected, let outline = superview as? InspectorOutlineView else { return false }
        return outline.hoveredRow >= 0 && outline.hoveredRow == outline.row(for: self)
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard showsHover else { return }
        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        // The shape of the source list selection, measured from what AppKit draws.
        NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 0), xRadius: 6, yRadius: 6).fill()
    }
}
