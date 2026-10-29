import AppKit
import KelpieCore
import SwiftUI

/// Every surface stays a direct subview for its whole life. Panes only change frames and visibility.
final class TerminalStack: NSView {
    private let surfaces = NSHashTable<NSView>.weakObjects()
    private var panes = PaneLayout()
    private var views: [TerminalID: NSView] = [:]
    private weak var selected: NSView?

    override var isFlipped: Bool {
        true
    }

    func add(_ view: NSView) {
        view.isHidden = true
        surfaces.add(view)
        addSubview(view)
    }

    func show(_ layout: PaneLayout, views: [TerminalID: NSView]) {
        panes = layout
        self.views = views
        arrange()
    }

    override func layout() {
        super.layout()
        arrange()
    }

    private func arrange() {
        let frames = panes.frames(in: bounds)
        var shown: [NSView] = []
        for pane in panes.panes {
            guard let rect = frames.panes[pane.id], let view = views[pane.selected] else { continue }
            view.frame = backingAlignedRect(rect, options: .alignAllEdgesNearest)
            view.isHidden = false
            shown.append(view)
        }
        let focused = panes.focusedTerminal.flatMap { views[$0] }
        if focused !== selected {
            selected = focused
            if let focused { window?.makeFirstResponder(focused) }
        }
        for surface in surfaces.allObjects where !shown.contains(where: { $0 === surface }) {
            surface.isHidden = true
        }
    }
}

struct TerminalStackPane: NSViewRepresentable {
    let stack: TerminalStack

    func makeNSView(context _: Context) -> TerminalStack {
        stack
    }

    func updateNSView(_: TerminalStack, context _: Context) {}
}
