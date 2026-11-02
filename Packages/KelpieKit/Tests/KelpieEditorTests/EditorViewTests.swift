import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// The edited dot, the save and the colours are what the user trusts to know whether the file on disk matches the screen.
@MainActor
struct EditorViewTests {
    private let folder: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
    }

    private func editor(_ text: String, name: String = "main.swift") throws -> EditorView {
        let path = "\(folder)/\(name)"
        try Data(text.utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        view.layoutSubtreeIfNeeded()
        return view
    }

    private func colour(at index: Int, in view: EditorView) -> NSColor? {
        view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil) as? NSColor
    }

    @Test func aLoadedFileIsNotEdited() throws {
        let view = try editor("let a = 1\n")

        #expect(!view.isEdited)
        #expect(view.text == "let a = 1\n")
    }

    /// Setting the text leaves the cursor at the end, and the first keystroke then scrolled a large file to its last line.
    @Test func aFileOpensWithTheCursorAtTheTop() throws {
        let view = try editor("let a = 1\nlet b = 2\n")

        #expect(view.textView.selectedRange() == NSRange(location: 0, length: 0))
    }

    @Test func typingMarksTheFileEditedAndTellsTheTabOnce() throws {
        let view = try editor("let a = 1\n")
        var changes = 0
        view.onChange = { changes += 1 }

        view.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        view.textView.insertText("y", replacementRange: NSRange(location: 1, length: 0))

        #expect(view.isEdited)
        #expect(changes == 1)
    }

    @Test func deletingWhatWasTypedClearsTheMark() throws {
        let view = try editor("let a = 1\n")

        view.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        view.textView.insertText("", replacementRange: NSRange(location: 0, length: 1))

        #expect(!view.isEdited)
    }

    @Test func savingWritesTheTextAndClearsTheMark() throws {
        let view = try editor("let a = 1\n")
        var changes = 0
        view.onChange = { changes += 1 }
        view.textView.insertText("// top\n", replacementRange: NSRange(location: 0, length: 0))

        try view.save()

        #expect(!view.isEdited)
        #expect(changes == 2)
        #expect(try String(contentsOfFile: "\(folder)/main.swift", encoding: .utf8) == "// top\nlet a = 1\n")
    }

    @Test func keywordsAreColouredOnScreenButNotInTheText() async throws {
        let view = try editor("let a = \"x\"\n")
        let keyword = EditorPalette.color(for: .keyword)
        await view.coloursSettled()

        #expect(colour(at: 0, in: view) == keyword)
        #expect(view.textView.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor != keyword)
    }

    /// Keystrokes typed while a parse runs wait and go to the parser together, in the order they were typed.
    @Test func codeTypedDuringAParseIsColouredOnceTheParserCatchesUp() async throws {
        let view = try editor("\n")

        for (offset, character) in "let b = \"x\"".enumerated() {
            view.textView.insertText(String(character), replacementRange: NSRange(location: offset, length: 0))
        }
        await view.coloursSettled()

        #expect(colour(at: 0, in: view) == EditorPalette.color(for: .keyword))
        #expect(colour(at: 8, in: view) == EditorPalette.color(for: .string))
    }

    @Test func openingACommentRecoloursTheLinesBelowIt() async throws {
        let view = try editor("\nlet a = 1\n*/\n")
        await view.coloursSettled()

        view.textView.insertText("/*", replacementRange: NSRange(location: 0, length: 0))
        await view.coloursSettled()

        #expect(colour(at: 3, in: view) == EditorPalette.color(for: .comment))
    }

    /// A result computed for the text before a reload must never colour the text after it.
    @Test func aReloadDropsColoursOfTheOldText() async throws {
        let view = try editor("let a = 1\n")

        view.reload(TextFile(path: "\(folder)/main.swift", text: "// a = 1\n"))
        await view.coloursSettled()

        #expect(colour(at: 0, in: view) == EditorPalette.color(for: .comment))
    }

    @Test func aFileWithoutAGrammarIsPlain() async throws {
        let view = try editor("let a = 1\n", name: "notes.txt")
        await view.coloursSettled()

        #expect(colour(at: 0, in: view) == nil)
    }

    @Test func reloadKeepsTheSelectionInsideTheNewTextAndForgetsUndo() throws {
        let view = try editor("let a = 1\nlet b = 2\nlet c = 3\n")
        view.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        view.textView.setSelectedRange(NSRange(location: 25, length: 3))
        #expect(view.textView.undoManager?.canUndo == true)

        view.reload(TextFile(path: "\(folder)/main.swift", text: "let a = 1\n"))

        #expect(view.text == "let a = 1\n")
        #expect(NSMaxRange(view.textView.selectedRange()) <= 10)
        #expect(view.textView.undoManager?.canUndo == false)
        #expect(!view.isEdited)
    }

    @Test func theGutterWidensForFourDigitLineNumbers() throws {
        let short = try editor("let a = 1\n")
        let long = try editor(String(repeating: "let a = 1\n", count: 1200), name: "long.swift")

        let gutter = try #require(short.verticalRulerView?.ruleThickness)
        #expect(try #require(long.verticalRulerView?.ruleThickness) > gutter)
    }
}
