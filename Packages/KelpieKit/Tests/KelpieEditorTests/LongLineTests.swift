import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// Colouring and laying out a minified line of megabytes froze the app for seconds on every keystroke.
@MainActor
struct LongLineTests {
    private static let long = String(repeating: "[1,2],", count: 2000)

    private func editor(_ text: String, name: String) throws -> EditorView {
        let path = NSTemporaryDirectory() + "long-\(UUID().uuidString)-\(name)"
        try Data(text.utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        view.layoutSubtreeIfNeeded()
        return view
    }

    private func isColoured(_ view: EditorView) -> Bool {
        let length = (view.text as NSString).length
        return (0 ..< min(length, 200)).contains { index in
            view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil) != nil
        }
    }

    private func wraps(_ view: EditorView) -> Bool {
        view.textView.textContainer?.widthTracksTextView == true && !view.textView.isHorizontallyResizable
    }

    @Test func aFileWithAVeryLongLineOpensPlainAndWrapped() throws {
        let view = try editor("[\n" + Self.long + "\n]\n", name: "data.json")

        #expect(!isColoured(view))
        #expect(wraps(view))
    }

    @Test func aNormalFileKeepsItsColoursAndDoesNotWrap() async throws {
        let view = try editor("let a = [1, 2]\n", name: "main.swift")
        await view.coloursSettled()

        #expect(isColoured(view))
        #expect(!wraps(view))
    }

    /// The paste lands while the first parse is still running, and that parse must not colour the text afterwards.
    @Test func pastingAVeryLongLineTurnsColoursOffAndWrapsLines() async throws {
        let view = try editor("let a = [1, 2]\n", name: "main.swift")

        view.textView.setSelectedRange(NSRange(location: 15, length: 0))
        view.textView.insertText("let b = " + Self.long + "\n", replacementRange: view.textView.selectedRange())
        await view.coloursSettled()

        #expect(!isColoured(view))
        #expect(wraps(view))
    }

    @Test(arguments: [("", 0), ("abc", 3), ("ab\nabcd\nx", 4), ("ab\n", 2)])
    func theLongestLineIsMeasuredWithoutItsLineFeed(text: String, longest: Int) {
        #expect(LineStarts(text).longestLine(length: (text as NSString).length) == longest)
    }
}
