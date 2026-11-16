import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// Building a selection must never open a file or toggle a folder, and every action must reach the rows the user picked.
@MainActor
final class FileOutlineSelectionTests {
    /// AppKit's autofill check runs after the test on the window it focused, so the window must outlive the test.
    private static var windows: [NSWindow] = []
    private let model = WorkspaceModel()
    private let coordinator: FileOutline.Coordinator
    private let outline: NSOutlineView
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
    private var commands: [(CommandDescriptor, [String: String])] = []

    init() {
        coordinator = FileOutline.Coordinator(model: model)
        outline = FileOutline.makeOutline(coordinator: coordinator)
        outline.frame = NSRect(x: 0, y: 0, width: 300, height: 300)
        window.isReleasedWhenClosed = false
        Self.windows.append(window)
        window.contentView?.addSubview(outline)
        model.commands = { [unowned self] in commands.append(($0, $1)) }
        coordinator.update(tree(), in: outline)
        window.makeFirstResponder(outline)
    }

    private func tree() -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load([
            FolderEntry(name: "src", path: "/r/src", isFolder: true),
            FolderEntry(name: "a.md", path: "/r/a.md", isFolder: false),
            FolderEntry(name: "b.md", path: "/r/b.md", isFolder: false),
            FolderEntry(name: "c.md", path: "/r/c.md", isFolder: false),
        ], in: "/r")
        return tree
    }

    private var opened: [String] {
        commands.filter { [.openFile, .openMarkdown].contains($0.0) }.compactMap { $0.1["path"] }
    }

    private var ran: [[String: String]] {
        commands.map(\.1)
    }

    private func row(of path: String) -> Int {
        (0 ..< outline.numberOfRows).first { outline.item(atRow: $0) as? String == path } ?? -1
    }

    private var selected: [String] {
        outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) as? String }
    }

    private func select(_ paths: String...) {
        outline.selectRowIndexes(IndexSet(paths.map(row(of:))), byExtendingSelection: false)
    }

    /// AppKit changes the selection and then sends the click to the coordinator.
    private func click(_ path: String, _ modifiers: NSEvent.ModifierFlags = []) throws {
        let rect = outline.rect(ofRow: row(of: path))
        let point = outline.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil)
        try coordinator.click(#require(NSEvent.mouseEvent(
            with: .leftMouseUp, location: point, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0,
        )), in: outline)
    }

    private func key(keyCode: UInt16, _ characters: String, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode,
        ))
    }

    /// A folder opens once its rows are read, so these tests toggle one that is already open.
    private func openSource() {
        var open = tree()
        _ = open.expand("/r/src")
        open.load([FolderEntry(name: "d.md", path: "/r/src/d.md", isFolder: false)], in: "/r/src")
        coordinator.update(open, in: outline)
    }

    @Test func aPlainClickOpensAFileAndTogglesAFolder() throws {
        openSource()

        select("/r/b.md")
        try click("/r/b.md")
        select("/r/src")
        try click("/r/src")

        #expect(opened == ["/r/b.md"])
        #expect(!outline.isItemExpanded(outline.item(atRow: row(of: "/r/src"))))
    }

    @Test func aCommandClickThatLeavesOneRowOpensNothing() throws {
        select("/r/c.md")

        try click("/r/a.md", .command)

        #expect(opened.isEmpty)
    }

    @Test func aShiftClickOnAFolderTogglesNothing() throws {
        select("/r/src")

        try click("/r/src", .shift)

        #expect(opened.isEmpty)
        #expect(!outline.isItemExpanded(outline.item(atRow: row(of: "/r/src"))))
    }

    @Test func aClickOnASelectionOfSeveralRowsOpensNothing() throws {
        select("/r/a.md", "/r/b.md")

        try click("/r/b.md")

        #expect(opened.isEmpty)
    }

    @Test func shiftArrowsExtendTheSelection() throws {
        select("/r/b.md")
        let down = try key(keyCode: 125, "\u{F701}", [.shift, .function, .numericPad])
        let up = try key(keyCode: 126, "\u{F700}", [.shift, .function, .numericPad])

        outline.keyDown(with: down)
        #expect(selected == ["/r/b.md", "/r/c.md"])
        outline.keyDown(with: up)
        outline.keyDown(with: up)
        #expect(selected == ["/r/a.md", "/r/b.md"])
    }

    /// The Edit menu's Select All sends this action to the view that has the keys.
    @Test func selectAllSelectsEveryShownRow() {
        window.firstResponder?.tryToPerform(#selector(NSResponder.selectAll(_:)), with: nil)

        #expect(selected == ["/r/src", "/r/a.md", "/r/b.md", "/r/c.md"])
    }

    @Test func returnOpensEverySelectedFileAndSkipsFolders() throws {
        select("/r/src", "/r/a.md", "/r/c.md")

        try outline.keyDown(with: key(keyCode: 36, "\r"))

        #expect(opened == ["/r/a.md", "/r/c.md"])
        #expect(!outline.isItemExpanded(outline.item(atRow: row(of: "/r/src"))))
    }

    @Test func f2RenamesNothingWithSeveralRowsSelected() throws {
        select("/r/a.md", "/r/b.md")

        #expect(try !window.performKeyEquivalent(with: key(keyCode: 120, "\u{F705}", [.function])))

        #expect(window.firstResponder === outline)
    }

    @Test func aMenuOpenedWithoutAClickTargetsTheWholeSelection() throws {
        select("/r/b.md", "/r/c.md")
        let menu = try #require(outline.menu)

        coordinator.menuNeedsUpdate(menu)
        try coordinator.choose(#require(menu.items.first { $0.title == "Copy Path" }))

        #expect(ran == [["paths": "/r/b.md\n/r/c.md"]])
    }

    @Test func aReloadKeepsEverySelectedRowThatStillExists() {
        select("/r/a.md", "/r/b.md", "/r/c.md")

        var next = FileTree(root: "/r")
        next.load([
            FolderEntry(name: "0.md", path: "/r/0.md", isFolder: false),
            FolderEntry(name: "a.md", path: "/r/a.md", isFolder: false),
            FolderEntry(name: "c.md", path: "/r/c.md", isFolder: false),
        ], in: "/r")
        coordinator.update(next, in: outline)

        #expect(selected == ["/r/a.md", "/r/c.md"])
    }

    @Test func theSelectedEntriesFollowTheOutlineOrder() {
        outline.selectRowIndexes([row(of: "/r/c.md")], byExtendingSelection: false)
        outline.selectRowIndexes([row(of: "/r/src")], byExtendingSelection: true)

        #expect(coordinator.selectedEntries.map(\.path) == ["/r/src", "/r/c.md"])
    }

    @Test func selectingByPathSelectsEveryShownRowAndSkipsTheRest() {
        coordinator.select(["/r/c.md", "/r/gone.md", "/r/a.md"])

        #expect(selected == ["/r/a.md", "/r/c.md"])
    }

    @Test func theMovedRowsAreSelectedOnceTheReloadShowsThem() {
        select("/r/a.md")
        coordinator.selectMoved(["/r/src/a.md", "/r/src/c.md"], awaiting: ["/r/src/a.md", "/r/src/c.md"])
        #expect(selected == ["/r/a.md"])

        var moved = FileTree(root: "/r")
        moved.load([
            FolderEntry(name: "src", path: "/r/src", isFolder: true),
            FolderEntry(name: "b.md", path: "/r/b.md", isFolder: false),
        ], in: "/r")
        _ = moved.expand("/r/src")
        moved.load([
            FolderEntry(name: "a.md", path: "/r/src/a.md", isFolder: false),
            FolderEntry(name: "c.md", path: "/r/src/c.md", isFolder: false),
        ], in: "/r/src")
        coordinator.update(moved, in: outline)

        #expect(selected == ["/r/src/a.md", "/r/src/c.md"])
    }

    /// An entry that already sat in the target shows before the reload, so it must not end the wait for the moved ones.
    @Test func aMixedMoveSelectsEveryAnsweredPathOnceTheMovedOnesShow() {
        var before = tree()
        _ = before.expand("/r/src")
        before.load([FolderEntry(name: "d.md", path: "/r/src/d.md", isFolder: false)], in: "/r/src")
        coordinator.update(before, in: outline)

        coordinator.selectMoved(["/r/src/d.md", "/r/src/a.md"], awaiting: ["/r/src/a.md"])
        var after = before
        after.load([
            FolderEntry(name: "a.md", path: "/r/src/a.md", isFolder: false),
            FolderEntry(name: "d.md", path: "/r/src/d.md", isFolder: false),
        ], in: "/r/src")
        coordinator.update(after, in: outline)

        #expect(selected == ["/r/src/a.md", "/r/src/d.md"])
    }

    @Test func aMoveWhereNothingMovedSelectsTheGivenPathsAtOnce() {
        coordinator.selectMoved(["/r/a.md", "/r/c.md"], awaiting: [])

        #expect(selected == ["/r/a.md", "/r/c.md"])
    }

    @Test func theModelFollowsTheSelection() {
        select("/r/a.md", "/r/c.md")

        #expect(model.selectedFiles.map(\.path) == ["/r/a.md", "/r/c.md"])
    }

    @Test func returnOnOneFolderStillTogglesIt() throws {
        openSource()
        select("/r/src")

        try outline.keyDown(with: key(keyCode: 36, "\r"))

        #expect(!outline.isItemExpanded(outline.item(atRow: row(of: "/r/src"))))
    }
}
