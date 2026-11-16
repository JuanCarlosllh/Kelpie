import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The menu and its shortcuts must act on the row the user means, and only while the file list has the keys.
@MainActor
final class FileOutlineMenuTests {
    private let model = WorkspaceModel()
    private let coordinator: FileOutline.Coordinator
    private let outline: NSOutlineView
    private var ran: [(String, [String: String])] = []

    init() {
        coordinator = FileOutline.Coordinator(model: model)
        outline = FileOutline.makeOutline(coordinator: coordinator)
        model.commands = { [unowned self] command, arguments in ran.append((command.id.rawValue, arguments)) }
        model.editors = [InstalledEditor(editor: ExternalEditor("dev.zed.Zed", "Zed"), application: URL(filePath: "/Applications/Zed.app"))]
    }

    private func show(_ tree: FileTree) {
        coordinator.update(tree, in: outline)
    }

    private func tree() -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load([
            FolderEntry(name: "src", path: "/r/src", isFolder: true),
            FolderEntry(name: "README.md", path: "/r/README.md", isFolder: false),
        ], in: "/r")
        return tree
    }

    private func row(of path: String) -> Int {
        outline.row(forItem: (0 ..< outline.numberOfRows).lazy.compactMap { self.outline.item(atRow: $0) }.first { $0 as? String == path })
    }

    private func key(_ characters: String, _ modifiers: NSEvent.ModifierFlags, keyCode: UInt16 = 8, in window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode,
        ))
    }

    private func window(focused: Bool) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let other = NSTextField()
        window.contentView = NSView()
        window.contentView?.addSubview(outline)
        window.contentView?.addSubview(other)
        window.makeFirstResponder(focused ? outline : other)
        return window
    }

    @Test func theMenuOfAFileShowsItsItemsAndShortcuts() {
        show(tree())

        let items = coordinator.menuItems(forRow: row(of: "/r/README.md"))

        #expect(items.map { $0.isSeparatorItem ? "-" : $0.title } == [
            "New File", "New Folder", "-", "Copy", "Copy Path", "Copy Relative Path", "Duplicate", "-", "Open", "Open in Browser", "Open With",
            "Reveal in Finder",
            "-", "Rename", "Move to Trash",
        ])
        #expect(items[10].submenu?.items.map(\.title) == ["Zed"])
        #expect(items[4].keyEquivalent == "c")
        #expect(items[4].keyEquivalentModifierMask == [.command, .option])
        #expect(items[5].keyEquivalentModifierMask == [.command, .option, .shift])
        #expect(items[13].keyEquivalent == "\u{F705}")
        #expect(items[13].keyEquivalentModifierMask == [])
    }

    @Test func moveToTrashShowsCommandBackspaceInRed() throws {
        show(tree())

        let trash = try #require(coordinator.menuItems(forRow: row(of: "/r/src")).last)

        #expect(trash.keyEquivalent == "\u{8}")
        #expect(trash.keyEquivalentModifierMask == [.command])
        #expect(trash.attributedTitle?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .systemRed)
    }

    @Test func theDeleteKeyWithCommandTrashesTheSelectedRow() throws {
        show(tree())
        let window = window(focused: true)
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        #expect(try outline.performKeyEquivalent(with: key("\u{7F}", [.command], keyCode: 51, in: window)))

        #expect(ran.map(\.0) == ["files.trash"])
        #expect(ran.map(\.1) == [["path": "/r/README.md"]])
    }

    @Test func anItemActsOnTheClickedRowAndNotOnTheSelection() throws {
        show(tree())
        outline.selectRowIndexes([row(of: "/r/src")], byExtendingSelection: false)

        let copyPath = try #require(coordinator.menuItems(forRow: row(of: "/r/README.md")).first { $0.title == "Copy Path" })
        coordinator.choose(copyPath)

        #expect(ran.map(\.0) == ["files.copyPath"])
        #expect(ran.map(\.1) == [["path": "/r/README.md"]])
    }

    @Test func openWithAndRevealActOnTheClickedRow() throws {
        show(tree())
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)
        let items = coordinator.menuItems(forRow: row(of: "/r/src"))

        try coordinator.choose(#require(items.first { $0.title == "Open With" }?.submenu?.items.first))
        try coordinator.choose(#require(items.first { $0.title == "Reveal in Finder" }))

        #expect(ran.map(\.0) == ["files.openWith", "files.showInFinder"])
        #expect(ran.map(\.1) == [["app": "dev.zed.Zed", "path": "/r/src"], ["path": "/r/src"]])
    }

    @Test func theEmptyAreaShowsOnlyNewFileAndNewFolder() {
        show(tree())

        #expect(coordinator.menuItems(forRow: -1).map(\.title) == ["New File", "New Folder"])
    }

    private func rightClick(on path: String?, in window: NSWindow) throws -> NSEvent {
        outline.frame = NSRect(x: 0, y: 0, width: 300, height: 300)
        let height = path.map { outline.rect(ofRow: row(of: $0)).midY } ?? outline.rect(ofRow: outline.numberOfRows - 1).maxY + 40
        return try #require(NSEvent.mouseEvent(
            with: .rightMouseDown, location: outline.convert(NSPoint(x: 40, y: height), to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0,
        ))
    }

    @Test func aRightClickOnTheEmptyAreaShowsOnlyNewFileAndNewFolderEvenWithASelection() throws {
        show(tree())
        let window = window(focused: true)
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        let items = try coordinator.menuItems(openedBy: rightClick(on: nil, in: window))

        #expect(items.map(\.title) == ["New File", "New Folder"])
    }

    @Test func aRightClickOnARowTargetsThatRow() throws {
        show(tree())
        let window = window(focused: true)
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        let items = try coordinator.menuItems(openedBy: rightClick(on: "/r/src", in: window))
        try coordinator.choose(#require(items.first { $0.title == "Copy Path" }))

        #expect(ran.map(\.1) == [["path": "/r/src"]])
    }

    @Test func aMenuOpenedByTheKeyboardTargetsTheSelection() throws {
        show(tree())
        let window = window(focused: true)
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        let items = try coordinator.menuItems(openedBy: key("m", [.control, .option], keyCode: 46, in: window))
        try coordinator.choose(#require(items.first { $0.title == "Copy Path" }))

        #expect(ran.map(\.1) == [["path": "/r/README.md"]])
    }

    @Test func aMenuOpenedWithoutAClickTargetsTheSelectedRow() throws {
        show(tree())
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)
        let menu = try #require(outline.menu)

        coordinator.menuNeedsUpdate(menu)
        try coordinator.choose(#require(menu.items.first { $0.title == "Copy Path" }))

        #expect(ran.map(\.1) == [["path": "/r/README.md"]])
    }

    @Test func aMenuOpenedWithoutAClickOrASelectionTargetsTheEmptyArea() throws {
        show(tree())
        let menu = try #require(outline.menu)

        coordinator.menuNeedsUpdate(menu)

        #expect(menu.items.map(\.title) == ["New File", "New Folder"])
    }

    @Test func aRightClickOnARowOfTheSelectionListsOnlyTheItemsForManyEntries() {
        show(tree())
        outline.selectRowIndexes([row(of: "/r/src"), row(of: "/r/README.md")], byExtendingSelection: false)

        let items = coordinator.menuItems(forRow: row(of: "/r/README.md"))

        #expect(items.map { $0.isSeparatorItem ? "-" : $0.title } == [
            "Copy", "Copy Path", "Copy Relative Path", "Duplicate", "-", "Reveal in Finder", "-", "Move to Trash",
        ])
    }

    @Test func eachItemOnTheSelectionRunsItsCommandOnceWithEverySelectedPath() {
        show(tree())
        outline.selectRowIndexes([row(of: "/r/src"), row(of: "/r/README.md")], byExtendingSelection: false)
        let items = coordinator.menuItems(forRow: row(of: "/r/src"))

        for item in items where !item.isSeparatorItem {
            coordinator.choose(item)
        }

        let paths = "/r/src\n/r/README.md"
        #expect(ran.map(\.0) == ["files.copy", "files.copyPath", "files.copyPath", "files.duplicate", "files.showInFinder", "files.trash"])
        #expect(ran.map(\.1) == [
            ["paths": paths], ["paths": paths], ["paths": paths, "relative": "true"], ["paths": paths], ["paths": paths], ["paths": paths],
        ])
    }

    @Test func aRightClickOnARowOutsideTheSelectionTargetsThatRowAlone() throws {
        var tree = tree()
        tree.load([FolderEntry(name: "a.swift", path: "/r/src/a.swift", isFolder: false)], in: "/r/src")
        _ = tree.expand("/r/src")
        show(tree)
        outline.selectRowIndexes([row(of: "/r/src"), row(of: "/r/src/a.swift")], byExtendingSelection: false)

        let items = coordinator.menuItems(forRow: row(of: "/r/README.md"))
        try coordinator.choose(#require(items.first { $0.title == "Copy Path" }))

        #expect(items.contains { $0.title == "Rename" })
        #expect(ran.map(\.1) == [["path": "/r/README.md"]])
    }

    @Test func theCopyAndTrashShortcutsActOnTheWholeSelection() throws {
        show(tree())
        let window = window(focused: true)
        outline.selectRowIndexes([row(of: "/r/src"), row(of: "/r/README.md")], byExtendingSelection: false)

        #expect(try outline.performKeyEquivalent(with: key("c", [.command, .option], in: window)))
        #expect(try outline.performKeyEquivalent(with: key("C", [.command, .option, .shift], in: window)))
        #expect(try outline.performKeyEquivalent(with: key("\u{7F}", [.command], keyCode: 51, in: window)))

        let paths = "/r/src\n/r/README.md"
        #expect(ran.map(\.0) == ["files.copyPath", "files.copyPath", "files.trash"])
        #expect(ran.map(\.1) == [["paths": paths], ["paths": paths, "relative": "true"], ["paths": paths]])
    }

    @Test func aFilterResultGetsTheMenuOfItsPath() throws {
        show(FileTree(root: "/r", matches: [ListedFile(path: "src/core/a.tsx", isIgnored: false)], visibility: FileVisibility()))

        try coordinator.choose(#require(coordinator.menuItems(forRow: row(of: "/r/src/core/a.tsx")).first { $0.title == "Copy Relative Path" }))

        #expect(ran.map(\.1) == [["path": "/r/src/core/a.tsx", "relative": "true"]])
    }

    @Test func theCopyShortcutsActOnTheSelectedRowWhileTheListHasTheKeys() throws {
        show(tree())
        let window = window(focused: true)
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        #expect(try outline.performKeyEquivalent(with: key("c", [.command, .option], in: window)))
        #expect(try outline.performKeyEquivalent(with: key("C", [.command, .option, .shift], in: window)))

        #expect(ran.map(\.1) == [["path": "/r/README.md"], ["path": "/r/README.md", "relative": "true"]])
    }

    @Test func theCopyShortcutsDoNothingWhileAnotherViewHasTheKeys() throws {
        show(tree())
        let window = window(focused: false)
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        #expect(try !outline.performKeyEquivalent(with: key("c", [.command, .option], in: window)))
        #expect(ran.isEmpty)
    }
}
