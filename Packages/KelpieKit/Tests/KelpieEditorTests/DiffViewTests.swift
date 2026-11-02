import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

@MainActor
struct DiffViewTests {
    private static let tab = NSPasteboard.PasteboardType("dev.kelpie.test.tab")

    private func diff(_ patch: String, old: String?, new: String?) throws -> FileDiff {
        try FileDiff(
            change: FileChange(path: "a.swift", previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks(patch)),
            oldText: old,
            newText: new,
        )
    }

    private func view(_ diff: FileDiff) -> DiffView {
        let view = DiffView(diff: diff, path: "/w/a.swift")
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        view.layoutSubtreeIfNeeded()
        return view
    }

    private func colour(at index: Int, in view: DiffView) -> NSColor? {
        view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil) as? NSColor
    }

    @Test func aKeywordColoursOnTheRemovedAndTheAddedLineButNotInTheText() async throws {
        let view = try view(diff("@@ -1 +1 @@\n-let a = 1\n+var a = 1\n", old: "let a = 1\n", new: "var a = 1\n"))
        let keyword = EditorPalette.color(for: .keyword)

        await view.coloursSettled()

        #expect(colour(at: view.document.starts[1], in: view) == keyword)
        #expect(colour(at: view.document.starts[2], in: view) == keyword)
        #expect(view.textView.textStorage?.attribute(.foregroundColor, at: view.document.starts[1], effectiveRange: nil) as? NSColor != keyword)
        #expect(!view.textView.isEditable)
    }

    @Test func aReloadKeepsTheFirstVisibleLine() throws {
        let lines = (1 ... 300).map { "line \($0)\n" }.joined()
        let context = (1 ... 300).map { " line \($0)\n" }.joined()
        let view = try view(diff("@@ -1,300 +1,300 @@\n" + context, old: lines, new: lines))
        let target = view.document.starts[150]
        view.textView.scrollRangeToVisible(NSRange(location: target, length: 0))
        let before = try #require(view.firstVisibleRow)

        try view.show(diff("@@ -0,0 +1,2 @@\n+a\n+b\n@@ -1,300 +3,300 @@\n" + context, old: lines, new: "a\nb\n" + lines))

        let after = try #require(view.firstVisibleRow)
        #expect(before.oldNumber != nil)
        #expect(after.oldNumber == before.oldNumber)
        #expect(after.newNumber == before.newNumber.map { $0 + 2 })
    }

    @Test func aTabDraggedOverTheDiffGoesToThePaneThatTakesIt() throws {
        let host = NSView()
        host.registerForDraggedTypes([Self.tab])
        let view = try view(diff("@@ -1 +1 @@\n-a\n+b\n", old: "a\n", new: "b\n"))
        host.addSubview(view)

        #expect(view.dragHost(for: [Self.tab]) === host)
    }
}

/// A short added line must read as a whole green row, so the background reaches the right edge, not only the text.
@MainActor
struct DiffRenderTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 200), styleMask: [.titled], backing: .buffered, defer: false)

    @Test func anAddedLineIsGreenAcrossTheWholeWidth() throws {
        let diff = try FileDiff(
            change: FileChange(path: "a.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks("@@ -1 +1 @@\n-a\n+b\n")),
            oldText: "a\n",
            newText: "b\n",
        )
        let view = DiffView(diff: diff, path: "/w/a.txt")
        window.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)

        let edge = (image.pixelsWide - 20) ..< image.pixelsWide
        let green = edge.reduce(0) { count, column in
            count + (0 ..< image.pixelsHigh).count { row in
                guard let colour = image.colorAt(x: column, y: row)?.usingColorSpace(.sRGB) else { return false }
                return colour.greenComponent - colour.redComponent > 0.03
            }
        }
        #expect(green > 0)
    }
}
