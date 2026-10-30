import AppKit
import SwiftUI

/// Marks a frame for middle clicks without taking any hit, so SwiftUI keeps the clicks and drags.
final class MiddleClickTarget: NSView {
    var action: () -> Void = {}

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    static func target(under event: NSEvent, in root: NSView) -> MiddleClickTarget? {
        for view in root.subviews {
            if let target = view as? MiddleClickTarget, target.bounds.contains(target.convert(event.locationInWindow, from: nil)) {
                return target
            }
            if let target = target(under: event, in: view) { return target }
        }
        return nil
    }
}

struct MiddleClickArea: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context _: Context) -> MiddleClickTarget {
        MiddleClickTarget()
    }

    func updateNSView(_ view: MiddleClickTarget, context _: Context) {
        view.action = action
    }
}
