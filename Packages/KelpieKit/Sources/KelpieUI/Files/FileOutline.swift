import AppKit
import KelpieCore
import SwiftUI

enum FileActivation: Equatable {
    case open(String)
    case toggle(String)
}

/// An AppKit outline, because it loads rows lazily and brings arrow keys, type-select and disclosure for free.
struct FileOutline: NSViewRepresentable {
    let model: WorkspaceModel
    let tree: FileTree

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.documentView = Self.makeOutline(coordinator: context.coordinator)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let outline = scroll.documentView as? NSOutlineView else { return }
        context.coordinator.update(tree, in: outline)
    }

    static func makeOutline(coordinator: Coordinator) -> NSOutlineView {
        let outline = FileOutlineView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.allowsMultipleSelection = true
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.dataSource = coordinator
        outline.delegate = coordinator
        outline.target = coordinator
        outline.action = #selector(Coordinator.clicked(_:))
        outline.keys = coordinator
        allowDragging(outline)
        let menu = NSMenu()
        menu.delegate = coordinator
        outline.menu = menu
        coordinator.outline = outline
        return outline
    }

    @MainActor
    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate, OutlineKeys {
        private static let cell = NSUserInterfaceItemIdentifier("fileCell")
        private static let row = NSUserInterfaceItemIdentifier("fileRow")

        let model: WorkspaceModel
        weak var outline: NSOutlineView?
        private(set) var tree = FileTree()
        private var entries: [String: FolderEntry] = [:]
        /// The outline tracks rows by object, so each path keeps one string object across reloads.
        private var items: [String: NSString] = [:]
        private var isUpdating = false
        var renaming: FileRename?
        var awaitedRow: AwaitedRow?
        /// A reload would recycle the cell under the user's typing, so it waits for the rename to end.
        var deferredTree: FileTree?

        init(model: WorkspaceModel) {
            self.model = model
        }

        func update(_ tree: FileTree, in outline: NSOutlineView) {
            guard renaming == nil else {
                deferredTree = tree
                return
            }
            guard tree != self.tree else { return }
            if tree.root != self.tree.root {
                entries = [:]
                items = [:]
            }
            self.tree = tree
            isUpdating = true
            let selected = outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) }
            outline.reloadData()
            if tree.isFixed {
                outline.expandItem(nil, expandChildren: true)
            }
            var row = 0
            while !tree.isFixed, row < outline.numberOfRows {
                if let path = outline.item(atRow: row) as? String, tree.isExpanded(path), tree.children(of: path) != nil {
                    outline.expandItem(outline.item(atRow: row))
                }
                row += 1
            }
            outline.selectRowIndexes(IndexSet(selected.map(outline.row(forItem:)).filter { $0 >= 0 }), byExtendingSelection: false)
            isUpdating = false
            showAwaitedRow()
        }

        func row(of path: String, in outline: NSOutlineView) -> Int {
            items[path].map(outline.row(forItem:)) ?? -1
        }

        var selectedEntries: [FolderEntry] {
            guard let outline else { return [] }
            return outline.selectedRowIndexes.compactMap { entry(atRow: $0, in: outline) }
        }

        /// Paths the list does not show are left out.
        func select(_ paths: [String]) {
            guard let outline else { return }
            let rows = IndexSet(paths.map { row(of: $0, in: outline) }.filter { $0 >= 0 })
            outline.selectRowIndexes(rows, byExtendingSelection: false)
            rows.first.map(outline.scrollRowToVisible)
        }

        func entry(atRow row: Int, in outline: NSOutlineView) -> FolderEntry? {
            guard (0 ..< outline.numberOfRows).contains(row), let path = outline.item(atRow: row) as? String else { return nil }
            return entries[path]
        }

        func activation(ofRow row: Int, in outline: NSOutlineView) -> FileActivation? {
            entry(atRow: row, in: outline).map { $0.isFolder ? .toggle($0.path) : .open($0.path) }
        }

        func activate(row: Int, in outline: NSOutlineView) {
            switch activation(ofRow: row, in: outline) {
            case let .open(path):
                model.openFile(path)
            case .toggle:
                let item = outline.item(atRow: row)
                if outline.isItemExpanded(item) { outline.collapseItem(item) } else { outline.expandItem(item) }
            case nil:
                break
            }
        }

        /// Several rows open each file and leave the folders as they are.
        func activateSelection(in outline: NSOutlineView) {
            let rows = outline.selectedRowIndexes
            guard rows.count > 1 else { return activate(row: outline.selectedRow, in: outline) }
            for case let .open(path)? in rows.map({ activation(ofRow: $0, in: outline) }) {
                model.openFile(path)
            }
        }

        func leave() {
            model.focusTerminal()
        }

        @objc func clicked(_ outline: NSOutlineView) {
            NSApp.currentEvent.map { click($0, in: outline) }
        }

        /// A click that builds a selection only changes it, so ⌘ and ⇧ never open or toggle.
        func click(_ event: NSEvent, in outline: NSOutlineView) {
            guard let outline = outline as? FileOutlineView, event.modifierFlags.isDisjoint(with: [.command, .shift]),
                  outline.selectedRowIndexes.count == 1,
                  let row = outline.activatedRow(clickAt: event.locationInWindow, clickCount: event.clickCount) else { return }
            activate(row: row, in: outline)
        }

        /// The outline asks this once per folder and then each child by index, so the entries are noted here and not per child.
        func outlineView(_: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            let list = children(of: item)
            for entry in list {
                entries[entry.path] = entry
            }
            return list.count
        }

        func outlineView(_: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            let path = children(of: item)[index].path
            if let existing = items[path] { return existing }
            let created = path as NSString
            items[path] = created
            return created
        }

        func outlineView(_: NSOutlineView, isItemExpandable item: Any) -> Bool {
            (item as? String).flatMap { entries[$0] }?.isFolder ?? false
        }

        func outlineView(_ outline: NSOutlineView, viewFor _: NSTableColumn?, item: Any) -> NSView? {
            guard let path = item as? String, let entry = entries[path] else { return nil }
            let cell = outline.makeView(withIdentifier: Self.cell, owner: self) as? NSTableCellView ?? Self.makeCell()
            cell.textField?.stringValue = entry.name
            cell.textField?.textColor = entry.isIgnored ? .secondaryLabelColor : .labelColor
            cell.imageView?.image = FileIcon.image(named: entry.name, isFolder: entry.isFolder)
            cell.imageView?.alphaValue = entry.isIgnored ? 0.5 : 1
            return cell
        }

        func outlineView(_ outline: NSOutlineView, rowViewForItem _: Any) -> NSTableRowView? {
            if let reused = outline.makeView(withIdentifier: Self.row, owner: self) as? FileRowView { return reused }
            let created = FileRowView()
            created.identifier = Self.row
            return created
        }

        /// Filter results keep every folder they hold, so opening and closing them by hand never reads or forgets a folder.
        func outlineViewItemDidExpand(_ notification: Notification) {
            guard !isUpdating, !tree.isFixed, let path = notification.userInfo?["NSObject"] as? String else { return }
            model.expandFolder(path)
        }

        func outlineViewItemDidCollapse(_ notification: Notification) {
            guard !isUpdating, !tree.isFixed, let path = notification.userInfo?["NSObject"] as? String else { return }
            model.collapseFolder(path)
        }

        private func children(of item: Any?) -> [FolderEntry] {
            guard let folder = (item as? String) ?? tree.root else { return [] }
            return tree.children(of: folder) ?? []
        }

        private static func makeCell() -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = Self.cell
            let image = NSImageView()
            let text = NSTextField(labelWithString: "")
            text.lineBreakMode = .byTruncatingMiddle
            for view in [image, text] as [NSView] {
                view.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(view)
            }
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 16),
                image.heightAnchor.constraint(equalToConstant: 16),
                text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 4),
                text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -2),
                text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            cell.imageView = image
            cell.textField = text
            return cell
        }
    }
}

final class FileOutlineView: InspectorOutlineView {
    var coordinator: FileOutline.Coordinator? {
        keys as? FileOutline.Coordinator
    }

    static func find(in view: NSView) -> FileOutlineView? {
        view as? FileOutlineView ?? view.subviews.lazy.compactMap(find(in:)).first
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self, let coordinator, coordinator.performShortcut(event) else {
            return super.performKeyEquivalent(with: event)
        }
        return true
    }

    func selectFirstFile() {
        let row = (0 ..< numberOfRows).first { coordinator?.activation(ofRow: $0, in: self).map { if case .open = $0 { true } else { false } } ?? false }
        guard let row = row ?? (numberOfRows > 0 ? 0 : nil) else { return }
        selectRowIndexes([row], byExtendingSelection: false)
        scrollRowToVisible(row)
    }
}
