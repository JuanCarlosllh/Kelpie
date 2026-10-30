import AppKit
import KelpieCore

@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate {
    static let sidebarToggle = NSToolbarItem.Identifier("dev.kelpie.sidebar.toggle")

    var toggleSidebar: () -> Void = {}

    func toolbarDefaultItemIdentifiers(_: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.sidebarToggle, .sidebarTrackingSeparator]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar _: Bool) -> NSToolbarItem? {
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
