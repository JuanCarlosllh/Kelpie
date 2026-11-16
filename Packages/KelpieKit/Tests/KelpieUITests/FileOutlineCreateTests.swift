import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// New File and New Folder create the entry, then name it in place as Rename does.
@MainActor
final class FileOutlineCreateTests {
    /// AppKit's autofill check runs after the test on the field it focused, so the window must outlive the test.
    private static var windows: [NSWindow] = []
    private let model = WorkspaceModel()
    private let coordinator: FileOutline.Coordinator
    private let outline: NSOutlineView
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
    private var ran: [(String, [String: String])] = []
    private var created: [(String, [String: String])] = []
    private var answer: String?

    init() {
        coordinator = FileOutline.Coordinator(model: model)
        outline = FileOutline.makeOutline(coordinator: coordinator)
        outline.frame = NSRect(x: 0, y: 0, width: 300, height: 300)
        window.isReleasedWhenClosed = false
        Self.windows.append(window)
        window.contentView?.addSubview(outline)
        model.commands = { [unowned self] command, arguments in ran.append((command.id.rawValue, arguments)) }
        model.entryCreation = { [unowned self] command, arguments in
            created.append((command.id.rawValue, arguments))
            return answer
        }
        coordinator.update(tree(), in: outline)
        window.makeFirstResponder(outline)
    }

    private func tree(root added: [FolderEntry] = [], src: [FolderEntry] = []) -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load(
            [FolderEntry(name: "src", path: "/r/src", isFolder: true), FolderEntry(name: "README.md", path: "/r/README.md", isFolder: false)] + added,
            in: "/r",
        )
        _ = tree.expand("/r/src")
        tree.load(src, in: "/r/src")
        return tree
    }

    private func row(of path: String) -> Int {
        (0 ..< outline.numberOfRows).first { outline.item(atRow: $0) as? String == path } ?? -1
    }

    private var editor: NSTextView? {
        window.firstResponder as? NSTextView
    }

    private func choose(_ title: String, onRow row: Int) throws {
        try coordinator.choose(#require(coordinator.menuItems(forRow: row).first { $0.title == title }))
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 100 where !condition() {
            await Task.yield()
        }
        return condition()
    }

    @Test func newFileOnAFolderCreatesInsideItAndNamesTheNewRowOnceTheListShowsIt() async throws {
        answer = "/r/src/untitled"
        try choose("New File", onRow: row(of: "/r/src"))
        coordinator.update(tree(src: [FolderEntry(name: "untitled", path: "/r/src/untitled", isFolder: false)]), in: outline)

        #expect(await eventually { editor != nil })
        #expect(created.map(\.0) == ["files.newFile"])
        #expect(created.map(\.1) == [["path": "/r/src"]])
        let editor = try #require(editor)
        #expect(editor.string == "untitled")
        #expect(editor.selectedRange() == NSRange(location: 0, length: 8))
        #expect(outline.selectedRow == row(of: "/r/src/untitled"))
    }

    @Test func newFolderOnTheEmptyAreaCreatesInTheRoot() async throws {
        answer = "/r/untitled folder"
        try choose("New Folder", onRow: -1)
        coordinator.update(tree(root: [FolderEntry(name: "untitled folder", path: "/r/untitled folder", isFolder: true)]), in: outline)

        #expect(await eventually { editor != nil })
        #expect(created.map(\.0) == ["files.newFolder"])
        #expect(created.map(\.1) == [[:]])
        #expect(editor?.selectedRange() == NSRange(location: 0, length: 15))
    }

    @Test func newFileOnAFileCreatesBesideItAndEscapeKeepsItsDefaultName() async throws {
        answer = "/r/untitled"
        try choose("New File", onRow: row(of: "/r/README.md"))
        coordinator.update(tree(root: [FolderEntry(name: "untitled", path: "/r/untitled", isFolder: false)]), in: outline)
        #expect(await eventually { editor != nil })
        #expect(created.map(\.1) == [["path": "/r"]])

        try #require(editor).keyDown(with: key(keyCode: 53, "\u{1B}"))

        #expect(ran.isEmpty)
        #expect(window.firstResponder === outline)
        let cell = outline.view(atColumn: 0, row: row(of: "/r/untitled"), makeIfNecessary: false) as? NSTableCellView
        #expect(cell?.textField?.stringValue == "untitled")
    }

    @Test func aFailedCreationNamesNothing() async throws {
        model.fileFilter.query = "read"
        try choose("New File", onRow: row(of: "/r/src"))
        #expect(await eventually { !created.isEmpty })

        coordinator.update(tree(src: [FolderEntry(name: "untitled", path: "/r/src/untitled", isFolder: false)]), in: outline)

        #expect(editor == nil)
        #expect(ran.isEmpty)
    }

    @Test func aCreationClearsTheFilterThroughItsCommand() async throws {
        model.fileFilter.query = "read"
        answer = "/r/src/untitled"
        try choose("New File", onRow: row(of: "/r/src"))

        #expect(await eventually { !ran.isEmpty })
        #expect(ran.map(\.0) == ["files.filter"])
        #expect(ran.map(\.1) == [["query": ""]])
    }

    private func key(keyCode: UInt16, _ characters: String) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode,
        ))
    }
}
