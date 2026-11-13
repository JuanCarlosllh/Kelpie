import AppKit
import KelpieCore

/// The menu targets the clicked row, which AppKit rings without moving the selection, as in Finder.
extension FileOutline.Coordinator: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items = menuItems(forRow: outline?.clickedRow ?? -1)
    }

    func menuItems(forRow row: Int) -> [NSMenuItem] {
        let target = outline.flatMap { entry(atRow: row, in: $0) }
        return FileRowMenu.entries(for: target).map(menuItem)
    }

    func performShortcut(_ event: NSEvent, onRow row: Int) -> Bool {
        guard let outline, let item = FileRowMenu.item(matching: event, for: entry(atRow: row, in: outline)) else { return false }
        model.perform(item)
        return true
    }

    @objc func choose(_ item: NSMenuItem) {
        (item.representedObject as? ChosenFileItem).map { model.perform($0.item) }
    }

    private func menuItem(_ entry: FileRowMenuEntry) -> NSMenuItem {
        guard case let .item(chosen) = entry else { return .separator() }
        let item = NSMenuItem(title: chosen.title, action: #selector(choose(_:)), keyEquivalent: chosen.shortcut?.key ?? "")
        item.keyEquivalentModifierMask = chosen.shortcut?.modifiers ?? []
        if chosen.isDestructive {
            item.attributedTitle = NSAttributedString(string: chosen.title, attributes: [
                .foregroundColor: NSColor.systemRed, .font: NSFont.menuFont(ofSize: 0),
            ])
        }
        item.target = self
        item.representedObject = ChosenFileItem(item: chosen)
        return item
    }
}

private final class ChosenFileItem: NSObject {
    let item: FileRowMenuItem

    init(item: FileRowMenuItem) {
        self.item = item
    }
}
