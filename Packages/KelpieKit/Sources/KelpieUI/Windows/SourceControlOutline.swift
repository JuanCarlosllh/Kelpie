import AppKit
import KelpieCore
import SwiftUI

enum ChangeAction: Equatable {
    case preview(SourceControlContent.File)
    case keep(SourceControlContent.File)
    case previewReview(DiffScope)
    case review(DiffScope)
    case openFile(SourceControlContent.File)
    case leave
}

final class ChangeNode: NSObject {
    enum Kind: Equatable {
        case section(SourceControlContent.Section)
        case file(SourceControlContent.File)
        case commit(SourceControlContent.Commit)
        case more(String)
    }

    let id: String
    var kind: Kind

    init(id: String, kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

/// An AppKit source list, as the Files section uses, so rows select and take arrow keys.
/// Sections are plain rows, because AppKit's group rows drew their titles dark on the inspector glass.
struct SourceControlOutline: NSViewRepresentable {
    let model: WorkspaceModel
    let content: SourceControlContent
    let space: Space

    func makeCoordinator() -> Coordinator {
        Coordinator { [model] in model.perform($0) }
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
        context.coordinator.update(content, space: space, in: outline)
    }

    static func makeOutline(coordinator: Coordinator) -> NSOutlineView {
        let outline = ChangeOutlineView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("change"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.floatsGroupRows = false
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.dataSource = coordinator
        outline.delegate = coordinator
        outline.keys = coordinator
        outline.target = coordinator
        outline.action = #selector(Coordinator.clicked(_:))
        outline.doubleAction = #selector(Coordinator.doubleClicked(_:))
        let menu = NSMenu()
        menu.delegate = coordinator
        outline.menu = menu
        return outline
    }

    @MainActor
    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate, OutlineKeys {
        private static let row = NSUserInterfaceItemIdentifier("changeRow")

        fileprivate let perform: (ChangeAction) -> Void
        private var content: SourceControlContent?
        private var space: Space?
        /// The outline tracks rows by object, so each ID keeps one node across reloads.
        private var nodes: [String: ChangeNode] = [:]
        private var children: [String: [ChangeNode]] = [:]
        private var closedSections: Set<SourceControlContent.SectionKind> = [.branch]
        private var openCommits: Set<String> = []
        fileprivate var isUpdating = false
        fileprivate weak var shownOutline: NSOutlineView?

        init(perform: @escaping (ChangeAction) -> Void) {
            self.perform = perform
        }

        func update(_ content: SourceControlContent, space: Space, in outline: NSOutlineView) {
            shownOutline = outline
            guard content != self.content || space != self.space else { return }
            if space != self.space {
                nodes = [:]
                openCommits = []
            }
            self.content = content
            self.space = space
            children = [:]
            isUpdating = true
            defer { isUpdating = false }
            let selected = outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) }
            outline.reloadData()
            for section in children(of: nil) {
                guard case let .section(shown) = section.kind, !closedSections.contains(shown.kind) else { continue }
                outline.expandItem(section)
                for commit in children(of: section) where openCommits.contains(commit.id) {
                    outline.expandItem(commit)
                }
            }
            outline.selectRowIndexes(IndexSet(selected.map(outline.row(forItem:)).filter { $0 >= 0 }), byExtendingSelection: false)
        }

        func preview(ofRow row: Int, in outline: NSOutlineView) -> ChangeAction? {
            switch (outline.item(atRow: row) as? ChangeNode)?.kind {
            case let .file(file)?: .preview(file)
            case let .commit(commit)? where !commit.isMerge: .previewReview(.commit(commit.hash))
            default: nil
            }
        }

        func keep(ofRow row: Int, in outline: NSOutlineView) -> ChangeAction? {
            switch (outline.item(atRow: row) as? ChangeNode)?.kind {
            case let .file(file)?: .keep(file)
            case let .commit(commit)? where !commit.isMerge: .review(.commit(commit.hash))
            default: nil
            }
        }

        func activate(row: Int, in outline: NSOutlineView) {
            keep(ofRow: row, in: outline).map(perform)
        }

        func leave() {
            perform(.leave)
        }

        func outlineView(_: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            children(of: item as? ChangeNode).count
        }

        func outlineView(_: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            children(of: item as? ChangeNode)[index]
        }

        func outlineView(_: NSOutlineView, isItemExpandable item: Any) -> Bool {
            switch (item as? ChangeNode)?.kind {
            case .section?: true
            case let .commit(commit)?: !commit.files.isEmpty
            default: false
            }
        }

        func outlineView(_: NSOutlineView, shouldSelectItem item: Any) -> Bool {
            switch (item as? ChangeNode)?.kind {
            case .file?: true
            case let .commit(commit)?: !commit.isMerge
            default: false
            }
        }

        func outlineView(_ outline: NSOutlineView, viewFor _: NSTableColumn?, item: Any) -> NSView? {
            guard let node = item as? ChangeNode else { return nil }
            return ChangeCells.view(for: node, in: outline, owner: self)
        }

        func outlineView(_ outline: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
            guard let node = item as? ChangeNode else { return outline.rowHeight }
            return ChangeCells.height(of: node.kind, rowHeight: outline.rowHeight)
        }

        func outlineView(_ outline: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
            guard outlineView(outline, shouldSelectItem: item) else { return nil }
            if let reused = outline.makeView(withIdentifier: Self.row, owner: self) as? FileRowView { return reused }
            let created = FileRowView()
            created.identifier = Self.row
            return created
        }

        func outlineViewItemDidExpand(_ notification: Notification) {
            remember(notification, isOpen: true)
        }

        func outlineViewItemDidCollapse(_ notification: Notification) {
            remember(notification, isOpen: false)
        }

        private func remember(_ notification: Notification, isOpen: Bool) {
            guard !isUpdating, let node = notification.userInfo?["NSObject"] as? ChangeNode else { return }
            switch node.kind {
            case let .section(section):
                if isOpen { closedSections.remove(section.kind) } else { closedSections.insert(section.kind) }
            case .commit:
                if isOpen { openCommits.insert(node.id) } else { openCommits.remove(node.id) }
            case .file, .more:
                break
            }
        }

        /// The outline asks for the children once per row, so each list is built once per update.
        private func children(of parent: ChangeNode?) -> [ChangeNode] {
            let key = parent?.id ?? ""
            if let known = children[key] { return known }
            let list = build(parent?.kind)
            children[key] = list
            return list
        }

        private func build(_ parent: ChangeNode.Kind?) -> [ChangeNode] {
            guard let content else { return [] }
            switch parent {
            case nil:
                return content.sections.map { node("section:\($0.kind.rawValue)", .section($0)) }
            case let .section(section)?:
                switch section.kind {
                case .uncommitted: return files(content.uncommitted, in: section)
                case .branch: return files(content.branch, in: section)
                case .commits:
                    return content.commits.map { node("commit:\($0.hash)", .commit($0)) }
                        + more(content.moreCommits, of: "commit", in: section)
                }
            case let .commit(commit)?:
                return commit.files.map { node($0.id, .file($0)) }
            case .file?, .more?:
                return []
            }
        }

        private func files(_ group: SourceControlContent.Group, in section: SourceControlContent.Section) -> [ChangeNode] {
            group.files.map { node($0.id, .file($0)) } + more(group.more, of: "file", in: section)
        }

        private func more(_ count: Int, of noun: String, in section: SourceControlContent.Section) -> [ChangeNode] {
            guard count > 0 else { return [] }
            return [node("more:\(section.kind.rawValue)", .more(count == 1 ? "1 more \(noun)" : "\(count) more \(noun)s"))]
        }

        private func node(_ id: String, _ kind: ChangeNode.Kind) -> ChangeNode {
            if let existing = nodes[id] {
                existing.kind = kind
                return existing
            }
            let created = ChangeNode(id: id, kind: kind)
            nodes[id] = created
            return created
        }
    }
}

/// A click previews and a double click keeps, as in Xcode's navigator. Keys that move the selection preview the new row.
extension SourceControlOutline.Coordinator: NSMenuDelegate {
    @objc func clicked(_ outline: NSOutlineView) {
        guard let outline = outline as? InspectorOutlineView, let event = NSApp.currentEvent,
              let row = outline.activatedRow(clickAt: event.locationInWindow, clickCount: event.clickCount) else { return }
        click(row: row, count: 1, in: outline)
    }

    /// The arrow opens and closes its commit by itself, so a double click on it keeps nothing.
    @objc func doubleClicked(_ outline: NSOutlineView) {
        let row = outline.clickedRow
        guard row >= 0, let event = NSApp.currentEvent,
              !outline.frameOfOutlineCell(atRow: row).contains(outline.convert(event.locationInWindow, from: nil)) else { return }
        click(row: row, count: 2, in: outline)
    }

    func click(row: Int, count: Int, in outline: NSOutlineView) {
        let item = outline.item(atRow: row)
        if count == 1, case .section? = (item as? ChangeNode)?.kind {
            if outline.isItemExpanded(item) { outline.collapseItem(item) } else { outline.expandItem(item) }
            return
        }
        (count == 1 ? preview(ofRow: row, in: outline) : keep(ofRow: row, in: outline)).map(perform)
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard let outline = notification.object as? NSOutlineView else { return }
        selectionChanged(fromKeys: NSApp?.currentEvent?.type == .keyDown, in: outline)
    }

    func selectionChanged(fromKeys: Bool, in outline: NSOutlineView) {
        guard fromKeys, !isUpdating, outline.selectedRow >= 0 else { return }
        preview(ofRow: outline.selectedRow, in: outline).map(perform)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let outline = shownOutline else { return }
        menu.items = menuItems(forRow: outline.clickedRow, in: outline)
    }

    func menuItems(forRow row: Int, in outline: NSOutlineView) -> [NSMenuItem] {
        guard row >= 0, let node = outline.item(atRow: row) as? ChangeNode else { return [] }
        switch node.kind {
        case let .file(file):
            return [
                item(CommandDescriptor.openDiff.title, .keep(file)),
                item(CommandDescriptor.openFile.title, .openFile(file), isEnabled: file.change.status != .deleted),
            ]
        case let .commit(commit) where !commit.isMerge:
            return [item("Review Commit", .review(.commit(commit.hash)))]
        case let .section(section) where section.kind == .uncommitted:
            return [item("Review Uncommitted Changes", .review(.uncommitted))]
        case let .section(section) where section.kind == .branch:
            return [item("Review Branch", .review(.branch))]
        default:
            return []
        }
    }

    @objc func choose(_ item: NSMenuItem) {
        (item.representedObject as? ChosenAction).map { perform($0.action) }
    }

    private func item(_ title: String, _ action: ChangeAction, isEnabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: isEnabled ? #selector(choose(_:)) : nil, keyEquivalent: "")
        item.target = self
        item.representedObject = ChosenAction(action: action)
        item.isEnabled = isEnabled
        return item
    }
}

private final class ChosenAction: NSObject {
    let action: ChangeAction

    init(action: ChangeAction) {
        self.action = action
    }
}

final class ChangeOutlineView: InspectorOutlineView {}

extension WorkspaceModel {
    func perform(_ action: ChangeAction) {
        switch action {
        case let .preview(file): openDiff(file, preview: true)
        case let .keep(file): openDiff(file, preview: false)
        case let .previewReview(scope): openReview(scope, preview: true)
        case let .review(scope): openReview(scope)
        case let .openFile(file): openChangedFile(file)
        case .leave: focusTerminal()
        }
    }
}
