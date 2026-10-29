import AppKit
import SwiftUI

final class TerminalStack: NSView {
    private weak var selected: NSView?

    func add(_ view: NSView) {
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        view.isHidden = true
        addSubview(view)
    }

    func select(_ view: NSView?) {
        for subview in subviews {
            subview.isHidden = subview !== view
        }
        guard view !== selected else { return }
        selected = view
        if let view { window?.makeFirstResponder(view) }
    }
}

struct TerminalStackPane: NSViewRepresentable {
    let stack: TerminalStack

    func makeNSView(context _: Context) -> TerminalStack {
        stack
    }

    func updateNSView(_: TerminalStack, context _: Context) {}
}
