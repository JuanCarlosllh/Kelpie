import AppKit
import KelpieCore

/// A click on a selected row targets the selection, and on another row that row alone, which AppKit rings as in Finder.
/// VoiceOver and the keyboard open the menu without a click, so it then targets the selection.
extension FileOutline.Coordinator: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let outline else { return }
        menu.items = menuItems(forRow: outline.clickedRow >= 0 ? outline.clickedRow : outline.selectedRowIndexes.first ?? -1)
    }

    func menuItems(forRow row: Int) -> [NSMenuItem] {
        FileRowMenu.entries(for: targets(ofRow: row), editors: model.editors.map(\.editor)).map(menuItem)
    }

    /// Several rows have no Rename, so F2 never guesses which row the user meant.
    func performShortcut(_ event: NSEvent) -> Bool {
        guard let item = FileRowMenu.item(matching: event, for: selectedEntries) else { return false }
        perform(item)
        return true
    }

    private func targets(ofRow row: Int) -> [FolderEntry] {
        guard let outline else { return [] }
        if outline.selectedRowIndexes.contains(row) { return selectedEntries }
        return entry(atRow: row, in: outline).map { [$0] } ?? []
    }

    @objc func choose(_ item: NSMenuItem) {
        (item.representedObject as? ChosenFileItem).map { perform($0.item) }
    }

    private func perform(_ item: FileRowMenuItem) {
        switch item.action {
        case let .open(path):
            model.openFile(path)
        case let .run(command, arguments):
            model.run(command, arguments)
        case let .rename(path):
            beginRename(of: path)
        case let .create(command, arguments):
            Task {
                guard let path = await model.createEntry(command, arguments) else { return }
                beginRename(of: path)
            }
        }
    }

    private func menuItem(_ entry: FileRowMenuEntry) -> NSMenuItem {
        if case let .submenu(title, items) = entry { return submenuItem(title, items) }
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

    private func submenuItem(_ title: String, _ items: [FileRowMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu(title: title)
        item.submenu?.items = items.map { chosen in
            let child = menuItem(.item(chosen))
            child.image = editorIcon(for: chosen)
            return child
        }
        return item
    }

    private func editorIcon(for item: FileRowMenuItem) -> NSImage? {
        guard case let .run(_, arguments) = item.action else { return nil }
        return model.editors.first { $0.id == arguments["app"] }?.icon
    }
}

private final class ChosenFileItem: NSObject {
    let item: FileRowMenuItem

    init(item: FileRowMenuItem) {
        self.item = item
    }
}
