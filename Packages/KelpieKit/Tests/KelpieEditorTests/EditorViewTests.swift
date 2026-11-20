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

    private func isColoured(_ index: Int, as kind: HighlightKind, in view: EditorView) -> Bool {
        drawn(colour(at: index, in: view)) == drawn(view.style.colours.color(for: kind))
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

    // Catches: a colour request and a repaint of three screens on every scroll tick.
    @Test func aScrollInsideTheColouredLinesAsksForNothingAndOnePastThemeColoursWhatScrollsIn() async throws {
        let view = try editor((1 ... 2000).map { "let value\($0) = \($0)\n" }.joined())
        await view.coloursSettled()
        let line = try #require(view.textView.layoutManager).defaultLineHeight(for: view.style.font)

        view.contentView.scroll(to: NSPoint(x: 0, y: 3 * line))
        #expect(!view.isColouring)
        let top = (view.textView.string as NSString).range(of: "let value1501 ").location
        view.scroll(toCharacter: top)
        #expect(view.isColouring)
        await view.coloursSettled()
        #expect(isColoured(top, as: .keyword, in: view))
    }

    // Catches: the gutter asking the layout for every change mark of the file on every scroll tick.
    @Test func theGutterSkipsMarksOffScreenAndCutsALongMarkAtTheScreen() throws {
        let view = try editor((1 ... 2000).map { "line \($0)\n" }.joined(), name: "notes.txt")
        view.changeMarks = [
            LineMark(kind: .added, line: 1, count: 2000, oldLines: []),
            LineMark(kind: .changed, line: 1500, count: 2, oldLines: ["old"]),
            LineMark(kind: .removed, line: 1800, count: 0, oldLines: ["gone"]),
        ]
        let ruler = try #require(view.verticalRulerView as? LineNumberRuler)
        let shown = try #require(ruler.shownLines)

        let onScreen = ruler.markRects(within: shown)
        let all = ruler.markRects()

        #expect(shown.upperBound < 1500)
        #expect(all.count == 3)
        #expect(onScreen.map(\.0) == [view.changeMarks[0]])
        #expect(onScreen[0].1.intersection(ruler.bounds) == all[0].1.intersection(ruler.bounds))
    }

    @Test func keywordsAreColouredOnScreenButNotInTheText() async throws {
        let view = try editor("let a = \"x\"\n")
        await view.coloursSettled()

        #expect(isColoured(0, as: .keyword, in: view))
        #expect(drawn(view.textView.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor) !=
            drawn(view.style.colours.color(for: .keyword)))
    }

    /// Keystrokes typed while a parse runs wait and go to the parser together, in the order they were typed.
    @Test func codeTypedDuringAParseIsColouredOnceTheParserCatchesUp() async throws {
        let view = try editor("\n")

        for (offset, character) in "let b = \"x\"".enumerated() {
            view.textView.insertText(String(character), replacementRange: NSRange(location: offset, length: 0))
        }
        await view.coloursSettled()

        #expect(isColoured(0, as: .keyword, in: view))
        #expect(isColoured(8, as: .string, in: view))
    }

    @Test func openingACommentRecoloursTheLinesBelowIt() async throws {
        let view = try editor("\nlet a = 1\n*/\n")
        await view.coloursSettled()

        view.textView.insertText("/*", replacementRange: NSRange(location: 0, length: 0))
        await view.coloursSettled()

        #expect(isColoured(3, as: .comment, in: view))
    }

    /// A result computed for the text before a reload must never colour the text after it.
    @Test func aReloadDropsColoursOfTheOldText() async throws {
        let view = try editor("let a = 1\n")

        view.reload(TextFile(path: "\(folder)/main.swift", text: "// a = 1\n"))
        await view.coloursSettled()

        #expect(isColoured(0, as: .comment, in: view))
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

/// A settings change reaches open tabs, so it must never move the text the user reads, edit it or touch its undo.
@MainActor
struct EditorStyleChangeTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    private func editor(_ text: String, name: String = "main.swift") throws -> EditorView {
        let path = NSTemporaryDirectory() + "style-\(UUID().uuidString)-\(name)"
        try Data(text.utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        return view
    }

    private func style(_ change: (inout EditorSettings) -> Void) -> EditorStyle {
        var settings = EditorSettings()
        change(&settings)
        return EditorStyle(settings: settings)
    }

    private func topLine(of view: EditorView) throws -> Int {
        let layout = try #require(view.textView.layoutManager)
        let container = try #require(view.textView.textContainer)
        let point = NSPoint(x: 0, y: view.textView.visibleRect.minY - view.textView.textContainerOrigin.y + 1)
        let index = layout.characterIndexForGlyph(at: layout.glyphIndex(for: point, in: container))
        return view.lines.line(at: index)
    }

    private func hex(_ color: NSColor?, in appearance: NSAppearance.Name) throws -> String {
        var resolved: NSColor?
        try #require(NSAppearance(named: appearance)).performAsCurrentDrawingAppearance { resolved = color?.usingColorSpace(.sRGB) }
        let rgb = try #require(resolved)
        return String(
            format: "#%02x%02x%02x",
            Int((rgb.redComponent * 255).rounded()),
            Int((rgb.greenComponent * 255).rounded()),
            Int((rgb.blueComponent * 255).rounded()),
        )
    }

    @Test func aLargerFontKeepsTheTopLineAndTheSelection() throws {
        let view = try editor((1 ... 500).map { "line \($0)" }.joined(separator: "\n") + "\n", name: "notes.txt")
        let text = view.textView.string as NSString
        let target = text.range(of: "line 200\n").location
        view.apply(style { $0.fontSize = 13 })
        view.scroll(toCharacter: target)
        let selection = NSRange(location: text.range(of: "line 205").location, length: 4)
        view.textView.setSelectedRange(selection)
        let before = try topLine(of: view)

        view.apply(style { $0.fontSize = 20 })

        #expect(view.textView.font?.pointSize == 20)
        #expect(try topLine(of: view) == before)
        #expect(view.textView.selectedRange() == selection)
    }

    /// Non-contiguous layout once kept a part laid out before a font change, placed apart from the text above it.
    @Test func everyLineFollowsTheLineAboveAfterAFontChange() throws {
        let view = try editor((1 ... 300).map { "line \($0)" }.joined(separator: "\n") + "\n", name: "notes.txt")
        NSTextView(usingTextLayoutManager: false).typingAttributes = EditorStyle().attributes

        view.apply(style { $0.fontSize = 20 })

        let layout = try #require(view.textView.layoutManager)
        let text = view.textView.string as NSString
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: text.length))
        let tops = view.lines.starts.dropLast().map { layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: $0), effectiveRange: nil).minY }
        #expect(zip(tops, tops.dropFirst()).allSatisfy { $1 > $0 })
    }

    @Test(arguments: [(1, "a   b\n"), (0, "    ab\n"), (2, "ab  \n")])
    func tabInsertsSpacesToTheNextStop(cursor: Int, result: String) throws {
        let view = try editor("ab\n")
        view.apply(style { $0.insertsSpaces = true })
        view.textView.setSelectedRange(NSRange(location: cursor, length: 0))

        view.textView.insertTab(nil)

        #expect(view.text == result)
    }

    @Test func tabInsertsATabWhenSpacesAreOff() throws {
        let view = try editor("ab\n")
        view.textView.setSelectedRange(NSRange(location: 1, length: 0))

        view.textView.insertTab(nil)

        #expect(view.text == "a\tb\n")
    }

    @Test func saveCleansUpAndOneUndoBringsBackTheTextBefore() throws {
        let path = NSTemporaryDirectory() + "clean-\(UUID().uuidString).txt"
        try Data("a  \nb".utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        view.apply(style { $0.trimsWhitespace = true; $0.addsFinalNewline = true })
        let undo = try #require(view.textView.undoManager)
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        view.textView.insertText("x", replacementRange: NSRange(location: 5, length: 0))
        undo.endUndoGrouping()

        try view.save()

        #expect(try String(contentsOfFile: path, encoding: .utf8) == "a\nbx\n")
        #expect(view.text == "a\nbx\n")
        #expect(!view.isEdited)
        undo.undo()
        #expect(view.text == "a  \nbx")
        #expect(view.lines.count == 2)
    }

    @Test func saveWithoutCleanupWritesTheTextAsItIs() throws {
        let path = NSTemporaryDirectory() + "plain-\(UUID().uuidString).txt"
        try Data("a  \nb".utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        view.textView.insertText("x", replacementRange: NSRange(location: 5, length: 0))

        try view.save()

        #expect(try String(contentsOfFile: path, encoding: .utf8) == "a  \nbx")
    }

    @Test func invisiblesAreDrawnButNeverPutInTheText() throws {
        let view = try editor("a b\t\n")

        view.apply(style { $0.invisibles = .all })
        view.display()

        #expect(view.text == "a b\t\n")
        #expect(view.textView.textStorage?.string == "a b\t\n")
        #expect(!view.isEdited)
    }

    @Test func aStyleChangeIsNoEditAndNothingToUndo() throws {
        let view = try editor("let a = 1\n")

        view.apply(style { $0.fontSize = 18; $0.lineHeight = 1.5; $0.tabWidth = 8; $0.darkTheme = "nord" })

        #expect(!view.isEdited)
        #expect(view.textView.undoManager?.canUndo == false)
        #expect(view.text == "let a = 1\n")
    }

    @Test func aThemeChangeRepaintsTheKeyword() async throws {
        let view = try editor("let value = 1\n")
        await view.coloursSettled()

        view.apply(style { $0.darkTheme = "dracula" })
        await view.coloursSettled()

        let keyword = view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: 0, effectiveRange: nil) as? NSColor
        #expect(try hex(keyword, in: .darkAqua) == "#ff79c6")
        #expect(try hex(view.textView.backgroundColor, in: .darkAqua) == "#282a36")
    }

    @Test func theGutterWidensWithTheFontAndNarrowsWithoutNumbers() throws {
        let view = try editor("let a = 1\n")
        let ruler = try #require(view.verticalRulerView)
        let normal = ruler.ruleThickness

        view.apply(style { $0.fontSize = 26 })
        #expect(ruler.ruleThickness > normal)

        view.apply(style { $0.showsLineNumbers = false })
        #expect(ruler.ruleThickness < normal)
        #expect(view.rulersVisible)
    }
}
