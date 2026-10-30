import AppKit
import KelpieCore

@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate {
    static let sidebarToggle = NSToolbarItem.Identifier("dev.kelpie.sidebar.toggle")
    static let title = NSToolbarItem.Identifier("dev.kelpie.title")

    var toggleSidebar: () -> Void = {}
    private let titleView = WindowTitleView()

    func show(_ title: WindowTitle) {
        titleView.show(title)
    }

    func toolbarDefaultItemIdentifiers(_: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.sidebarToggle, .sidebarTrackingSeparator, Self.title]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar _: Bool) -> NSToolbarItem? {
        if identifier == Self.title {
            let item = NSToolbarItem(itemIdentifier: identifier)
            item.view = titleView
            item.visibilityPriority = .high
            return item
        }
        guard identifier == Self.sidebarToggle else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = "Sidebar"
        item.toolTip = "Show or hide the sidebar"
        item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: CommandDescriptor.toggleSidebar.title)
        item.isBordered = true
        item.target = self
        item.action = #selector(sidebarToggleClicked)
        return item
    }

    @objc private func sidebarToggleClicked() {
        toggleSidebar()
    }
}
