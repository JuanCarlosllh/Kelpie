import AppKit
import KelpieCore

/// The menu targets the clicked row, which AppKit rings without moving the selection, as in Finder.
/// VoiceOver and the keyboard open it without a click, so it then targets the first selected row.
extension FileOutline.Coordinator: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let outline else { return }
        menu.items = menuItems(forRow: outline.clickedRow >= 0 ? outline.clickedRow : outline.selectedRowIndexes.first ?? -1)
    }

    func menuItems(forRow row: Int) -> [NSMenuItem] {
        let target = outline.flatMap { entry(atRow: row, in: $0) }
        return FileRowMenu.entries(for: target, editors: model.editors.map(\.editor)).map(menuItem)
    }

    /// Rename never guesses which of several rows the user meant.
    func performShortcut(_ event: NSEvent) -> Bool {
        guard let outline, let row = outline.selectedRowIndexes.first,
              let item = FileRowMenu.item(matching: event, for: entry(atRow: row, in: outline)) else { return false }
        if case .rename = item.action, outline.selectedRowIndexes.count > 1 { return false }
        perform(item)
        return true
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
