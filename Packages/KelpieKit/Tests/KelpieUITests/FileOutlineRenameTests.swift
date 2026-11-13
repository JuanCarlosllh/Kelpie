import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// A rename edits the row's name in place, and only Return or a lost focus with a new name may run files.rename.
@MainActor
final class FileOutlineRenameTests {
    /// AppKit's autofill check runs after the test on the field it focused, so the window must outlive the test.
    private static var windows: [NSWindow] = []
    private let model = WorkspaceModel()
    private let coordinator: FileOutline.Coordinator
    private let outline: NSOutlineView
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
    private var ran: [(String, [String: String])] = []

    init() {
        coordinator = FileOutline.Coordinator(model: model)
        outline = FileOutline.makeOutline(coordinator: coordinator)
        outline.frame = NSRect(x: 0, y: 0, width: 300, height: 300)
        window.isReleasedWhenClosed = false
        Self.windows.append(window)
        window.contentView?.addSubview(outline)
        model.commands = { [unowned self] command, arguments in ran.append((command.id.rawValue, arguments)) }
        coordinator.update(tree(), in: outline)
        window.makeFirstResponder(outline)
    }

    private func tree(_ names: [String] = ["README.md"]) -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load([FolderEntry(name: "src", path: "/r/src", isFolder: true)] + names.map { FolderEntry(name: $0, path: "/r/\($0)", isFolder: false) }, in: "/r")
        return tree
    }

    private func row(of path: String) -> Int {
        (0 ..< outline.numberOfRows).first { outline.item(atRow: $0) as? String == path } ?? -1
    }

    private var editor: NSTextView? {
        window.firstResponder as? NSTextView
    }

    private func chooseRename(on path: String) throws {
        try coordinator.choose(#require(coordinator.menuItems(forRow: row(of: path)).first { $0.title == "Rename" }))
    }

    @Test func renameInTheMenuEditsTheNameWithoutItsExtensionSelected() throws {
        try chooseRename(on: "/r/README.md")

        let editor = try #require(editor)
        #expect(editor.string == "README.md")
        #expect(editor.selectedRange() == NSRange(location: 0, length: 6))
        #expect(outline.selectedRow == row(of: "/r/README.md"))
    }

    @Test func f2EditsTheWholeNameOfTheSelectedFolder() throws {
        outline.selectRowIndexes([row(of: "/r/src")], byExtendingSelection: false)

        #expect(try window.performKeyEquivalent(with: key(keyCode: 120, "\u{F705}", [.function])))

        let editor = try #require(editor)
        #expect(editor.string == "src")
        #expect(editor.selectedRange() == NSRange(location: 0, length: 3))
    }

    @Test func returnRunsOneRenameAndGivesTheKeysBackToTheList() throws {
        try chooseRename(on: "/r/README.md")
        let editor = try #require(editor)

        editor.insertText("NOTES", replacementRange: editor.selectedRange())
        try editor.keyDown(with: key(keyCode: 36, "\r"))

        #expect(ran.map(\.0) == ["files.rename"])
        #expect(ran.map(\.1) == [["path": "/r/README.md", "name": "NOTES.md"]])
        #expect(window.firstResponder === outline)
        #expect(coordinator.activation(ofRow: outline.selectedRow, in: outline) == .open("/r/README.md"))
    }

    @Test func escapeAndAnUnchangedNameRunNoRename() throws {
        try chooseRename(on: "/r/README.md")
        let editor = try #require(editor)
        editor.insertText("NOTES", replacementRange: editor.selectedRange())
        try editor.keyDown(with: key(keyCode: 53, "\u{1B}"))

        try chooseRename(on: "/r/README.md")
        try #require(self.editor).keyDown(with: key(keyCode: 36, "\r"))

        #expect(ran.isEmpty)
        #expect(window.firstResponder === outline)
        let cell = outline.view(atColumn: 0, row: row(of: "/r/README.md"), makeIfNecessary: false) as? NSTableCellView
        #expect(cell?.textField?.stringValue == "README.md")
        #expect(cell?.textField?.isEditable == false)
    }

    @Test func leavingTheFieldRunsTheRenameAsInFinder() throws {
        try chooseRename(on: "/r/README.md")
        let editor = try #require(editor)
        editor.insertText("NOTES", replacementRange: editor.selectedRange())

        let other = NSTextField()
        window.contentView?.addSubview(other)
        window.makeFirstResponder(other)

        #expect(ran.map(\.1) == [["path": "/r/README.md", "name": "NOTES.md"]])
    }

    @Test func aReloadWaitsUntilTheRenameEnds() throws {
        try chooseRename(on: "/r/README.md")
        let editor = try #require(editor)
        editor.insertText("NOTES", replacementRange: editor.selectedRange())

        coordinator.update(tree(["README.md", "a.txt"]), in: outline)

        #expect(self.editor === editor)
        #expect(editor.string == "NOTES.md")
        #expect(row(of: "/r/a.txt") == -1)
        try editor.keyDown(with: key(keyCode: 36, "\r"))
        #expect(row(of: "/r/a.txt") >= 0)
        #expect(ran.map(\.1) == [["path": "/r/README.md", "name": "NOTES.md"]])
    }

    @Test func theRenamedRowStaysSelectedOnceTheListShowsIt() {
        outline.selectRowIndexes([row(of: "/r/README.md")], byExtendingSelection: false)

        coordinator.followRename(of: "/r/README.md", to: "/r/NOTES.md")
        coordinator.update(tree(["NOTES.md"]), in: outline)

        #expect(outline.selectedRow == row(of: "/r/NOTES.md"))
    }

    @Test func aRenameOfAnotherRowLeavesTheSelectionAlone() {
        outline.selectRowIndexes([row(of: "/r/src")], byExtendingSelection: false)

        coordinator.followRename(of: "/r/README.md", to: "/r/NOTES.md")
        coordinator.update(tree(["NOTES.md"]), in: outline)

        #expect(outline.selectedRow == row(of: "/r/src"))
    }

    @Test func aRenameCanWaitForARowThatOnlyAReloadShows() throws {
        coordinator.beginRename(of: "/r/untitled")
        #expect(editor == nil)

        coordinator.update(tree(["README.md", "untitled"]), in: outline)

        let editor = try #require(editor)
        #expect(editor.string == "untitled")
        #expect(editor.selectedRange() == NSRange(location: 0, length: 8))
        #expect(outline.selectedRow == row(of: "/r/untitled"))
    }

    private func key(keyCode: UInt16, _ characters: String, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode,
        ))
    }
}
