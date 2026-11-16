import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct WorktreeBranchNameFieldTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
    private let field = WorktreeSourceField.makeField(accepting: WorktreeName.typeable, takesFocus: false)

    init() {
        window.contentView = field
        window.makeFirstResponder(field)
    }

    // Catches: Branch name keeping a pasted link whole as Smart does, so git refuses its colon
    @Test func aPastedLinkLosesWhatGitRefuses() throws {
        let editor = try #require(field.currentEditor() as? NSTextView)
        let board = NSPasteboard(name: NSPasteboard.Name("kelpie-test-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString("https://acme.atlassian.net/browse/ACME-12?x\n", forType: .string)
        editor.readSelection(from: board)

        #expect(editor.string == "https//acme.atlassian.net/browse/ACME-12x")
    }
}
