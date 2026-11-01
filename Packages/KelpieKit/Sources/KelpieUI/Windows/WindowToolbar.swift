import AppKit
import KelpieCore

@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate {
    static let sidebarToggle = NSToolbarItem.Identifier("dev.kelpie.sidebar.toggle")
    static let history = NSToolbarItem.Identifier("dev.kelpie.history")
    static let inspectorToggle = NSToolbarItem.Identifier("dev.kelpie.inspector.toggle")

    var toggleSidebar: () -> Void = {}
    var toggleInspector: () -> Void = {}
    var takeStep: (HistoryStep) -> Void = { _ in }
    /// Kept here because the first sync shows the history before AppKit asks for the group.
    let back = WindowToolbar.item(for: .back)
    let forward = WindowToolbar.item(for: .forward)
    private var canGoBack = false
    private var canGoForward = false

    override init() {
        super.init()
        for item in [back, forward] {
            item.target = self
            item.action = #selector(historyClicked)
        }
    }

    func showHistory(canGoBack: Bool, canGoForward: Bool) {
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        back.validate()
        forward.validate()
    }

    func toolbarDefaultItemIdentifiers(_: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.sidebarToggle, .sidebarTrackingSeparator, Self.history, .flexibleSpace, .inspectorTrackingSeparator, .flexibleSpace, Self.inspectorToggle]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar _: Bool) -> NSToolbarItem? {
        switch identifier {
        case Self.sidebarToggle: sidebarToggleItem()
        case Self.history: historyGroup()
        case Self.inspectorToggle: inspectorToggleItem()
        default: nil
        }
    }

    private func sidebarToggleItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: Self.sidebarToggle)
        item.label = "Sidebar"
        item.toolTip = "Show or hide the sidebar"
        item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: CommandDescriptor.toggleSidebar.title)
        item.isBordered = true
        item.target = self
        item.action = #selector(sidebarToggleClicked)
        return item
    }

    private func inspectorToggleItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: Self.inspectorToggle)
        item.label = "Inspector"
        item.toolTip = "Show or hide the inspector"
        item.image = NSImage(systemSymbolName: "sidebar.right", accessibilityDescription: CommandDescriptor.toggleInspector.title)
        item.isBordered = true
        item.target = self
        item.action = #selector(inspectorToggleClicked)
        return item
    }

    private func historyGroup() -> NSToolbarItemGroup {
        let group = NSToolbarItemGroup(itemIdentifier: Self.history)
        group.subitems = [back, forward]
        group.controlRepresentation = .expanded
        group.isNavigational = true
        return group
    }

    private static func item(for step: HistoryStep) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: NSToolbarItem.Identifier("dev.kelpie.history.\(step)"))
        item.label = step.command.title
        item.toolTip = step == .back ? "Show the tab you were in before" : "Show the tab you left with Back"
        item.image = NSImage(systemSymbolName: step == .back ? "chevron.left" : "chevron.right", accessibilityDescription: step.command.title)
        item.isBordered = true
        return item
    }

    @objc private func sidebarToggleClicked() {
        toggleSidebar()
    }

    @objc private func inspectorToggleClicked() {
        toggleInspector()
    }

    @objc private func historyClicked(_ sender: NSToolbarItem) {
        takeStep(sender === back ? .back : .forward)
    }
}

/// AppKit enables any item whose target takes its action, so the arrows answer from the history.
extension WindowToolbar: NSToolbarItemValidation {
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        switch item {
        case back: canGoBack
        case forward: canGoForward
        default: true
        }
    }
}
