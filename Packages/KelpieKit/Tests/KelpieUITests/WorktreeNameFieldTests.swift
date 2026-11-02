import AppKit
@testable import KelpieUI
import Testing

/// A branch name copied from a ticket or a chat often ends with a line break.
@MainActor
struct WorktreeNameFieldTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
    private let field = WorktreePrompt.nameField()

    init() {
        window.contentView = field
        window.makeFirstResponder(field)
    }

    private func paste(_ text: String, over range: NSRange) throws -> NSTextView {
        let editor = try #require(field.currentEditor() as? NSTextView)
        let board = NSPasteboard(name: NSPasteboard.Name("kelpie-test-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString(text, forType: .string)
        editor.setSelectedRange(range)
        editor.readSelection(from: board)
        return editor
    }

    @Test func aPastedLineBreakIsLeftOut() throws {
        let editor = try paste("ACME-1/fix\r\nlogin\n", over: NSRange(location: 0, length: 0))

        #expect(editor.string == "ACME-1/fixlogin")
        #expect(editor.selectedRange() == NSRange(location: 15, length: 0))
    }

    @Test func theCaretFollowsTheKeptTextOfAPasteInTheMiddle() throws {
        _ = try paste("ab", over: NSRange(location: 0, length: 0))
        let editor = try paste("x\ny:z", over: NSRange(location: 1, length: 0))

        #expect(editor.string == "axyzb")
        #expect(editor.selectedRange() == NSRange(location: 4, length: 0))
    }

    @Test func aTypedRefusedCharacterIsIgnored() throws {
        let editor = try #require(field.currentEditor() as? NSTextView)
        for key in ["a", ":", "b", "~", " "] {
            editor.insertText(key, replacementRange: editor.selectedRange())
        }

        #expect(editor.string == "ab ")
        #expect(editor.selectedRange() == NSRange(location: 3, length: 0))
    }

    @Test func aPasteOfOnlyRefusedCharactersStillReplacesTheSelection() throws {
        _ = try paste("abc", over: NSRange(location: 0, length: 0))
        let editor = try paste("\n", over: NSRange(location: 1, length: 1))

        #expect(editor.string == "ac")
        #expect(editor.selectedRange() == NSRange(location: 1, length: 0))
    }
}
