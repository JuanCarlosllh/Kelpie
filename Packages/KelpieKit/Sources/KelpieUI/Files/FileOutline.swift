import AppKit
import KelpieCore
import SwiftUI
import UniformTypeIdentifiers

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
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.dataSource = coordinator
        outline.delegate = coordinator
        outline.target = coordinator
        outline.action = #selector(Coordinator.clicked(_:))
        outline.coordinator = coordinator
        return outline
    }

    @MainActor
    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
        private static let cell = NSUserInterfaceItemIdentifier("fileCell")
        private static let row = NSUserInterfaceItemIdentifier("fileRow")

        private let model: WorkspaceModel
        private var tree = FileTree()
        private var entries: [String: FolderEntry] = [:]
        /// The outline tracks rows by object, so each path keeps one string object across reloads.
        private var items: [String: NSString] = [:]
        private var isUpdating = false

        init(model: WorkspaceModel) {
            self.model = model
        }

        func update(_ tree: FileTree, in outline: NSOutlineView) {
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
        }

        func activation(ofRow row: Int, in outline: NSOutlineView) -> FileActivation? {
            guard (0 ..< outline.numberOfRows).contains(row), let path = outline.item(atRow: row) as? String, let entry = entries[path] else { return nil }
            return entry.isFolder ? .toggle(path) : .open(path)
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

        func leave() {
            model.focusTerminal()
        }

        @objc func clicked(_ outline: NSOutlineView) {
            guard let outline = outline as? FileOutlineView, let event = NSApp.currentEvent,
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
            cell.imageView?.image = Self.icon(for: entry)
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

        private static func icon(for entry: FolderEntry) -> NSImage {
            let type = entry.isFolder ? UTType.folder : UTType(filenameExtension: (entry.name as NSString).pathExtension) ?? .data
            let icon = NSWorkspace.shared.icon(for: type)
            icon.size = NSSize(width: 16, height: 16)
            return icon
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

/// Return opens the selected row and Escape gives the keys back to the focused tab.
/// The rows show the pointing hand and the hover fill of the sidebar rows.
final class FileOutlineView: NSOutlineView {
    private static let returnKey: UInt16 = 36
    private static let enterKey: UInt16 = 76
    private static let escapeKey: UInt16 = 53

    weak var coordinator: FileOutline.Coordinator?
    private var hoverArea: NSTrackingArea?

    private(set) var hoveredRow = -1 {
        didSet {
            guard hoveredRow != oldValue else { return }
            for row in [oldValue, hoveredRow] where (0 ..< numberOfRows).contains(row) {
                rowView(atRow: row, makeIfNecessary: false)?.needsDisplay = true
            }
        }
    }

    var clickableRect: NSRect {
        numberOfRows > 0 ? rect(ofRow: 0).union(rect(ofRow: numberOfRows - 1)) : .zero
    }

    /// The arrow opens and closes its folder by itself, and the second click of a double click would undo the first.
    func activatedRow(clickAt locationInWindow: NSPoint, clickCount: Int) -> Int? {
        let point = convert(locationInWindow, from: nil)
        let row = row(at: point)
        guard clickCount == 1, row >= 0, !frameOfOutlineCell(atRow: row).contains(point) else { return nil }
        return row
    }

    func hover(at locationInWindow: NSPoint) {
        let point = convert(locationInWindow, from: nil)
        hoveredRow = visibleRect.contains(point) ? row(at: point) : -1
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        hover(at: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea { hoveredRow = -1 }
    }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        hover(at: event.locationInWindow)
    }

    /// The outline tiles itself whenever its rows change, so the hand follows the rows.
    override func tile() {
        super.tile()
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(clickableRect, cursor: .pointingHand)
    }

    static func find(in view: NSView) -> FileOutlineView? {
        view as? FileOutlineView ?? view.subviews.lazy.compactMap(find(in:)).first
    }

    func selectFirstFile() {
        let row = (0 ..< numberOfRows).first { coordinator?.activation(ofRow: $0, in: self).map { if case .open = $0 { true } else { false } } ?? false }
        guard let row = row ?? (numberOfRows > 0 ? 0 : nil) else { return }
        selectRowIndexes([row], byExtendingSelection: false)
        scrollRowToVisible(row)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case Self.returnKey, Self.enterKey: coordinator?.activate(row: selectedRow, in: self)
        case Self.escapeKey: coordinator?.leave()
        default: super.keyDown(with: event)
        }
    }
}

final class FileRowView: NSTableRowView {
    var showsHover: Bool {
        guard !isSelected, let outline = superview as? FileOutlineView else { return false }
        return outline.hoveredRow >= 0 && outline.hoveredRow == outline.row(for: self)
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard showsHover else { return }
        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        // The shape of the source list selection, measured from what AppKit draws.
        NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 0), xRadius: 6, yRadius: 6).fill()
    }
}
