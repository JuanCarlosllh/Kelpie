import AppKit
import KelpieCore
import SwiftUI

/// The details under the toolbar badge. Transient, so a click elsewhere closes it as in other Mac apps.
@MainActor
final class UsagePopover {
    private var popover: NSPopover?

    var isShown: Bool {
        popover?.isShown == true
    }

    var window: Int? {
        guard let popover, popover.isShown else { return nil }
        return popover.contentViewController?.view.window?.windowNumber
    }

    func toggle(tasks: ClaudeUsageTasks, anchor: NSView, actions: UsagePopoverView.Actions) {
        if isShown { return close() }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        let content = NSHostingController(rootView: UsagePopoverView(tasks: tasks, actions: actions))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: anchor.isFlipped ? .maxY : .minY)
        // An animated resize slides the whole popover, so a change of tab or an expanded project snaps instead.
        popover.animates = false
        self.popover = popover
    }

    func close() {
        popover?.close()
        popover = nil
    }
}
