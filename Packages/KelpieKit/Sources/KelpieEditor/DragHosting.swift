import AppKit

/// A scroll view whose text passes on the drags an enclosing view takes, such as a tab dragged onto a pane.
@MainActor
protocol DragHosting: NSView {}

extension DragHosting {
    func dragHost(for types: [NSPasteboard.PasteboardType]) -> NSView? {
        var view = superview
        while let candidate = view, Set(candidate.registeredDraggedTypes).isDisjoint(with: types) {
            view = candidate.superview
        }
        return view
    }
}
