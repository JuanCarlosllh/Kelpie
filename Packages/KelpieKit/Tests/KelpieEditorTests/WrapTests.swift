import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// Prose lines, as in markdown, must read without a sideways scroll, in a file tab and in a review.
@MainActor
struct EditorWrapTests {
    private static let prose = String(repeating: "word ", count: 120)

    private func editor(_ text: String, name: String = "notes.md") throws -> EditorView {
        let path = NSTemporaryDirectory() + "wrap-\(UUID().uuidString)-\(name)"
        try Data(text.utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        view.layoutSubtreeIfNeeded()
        return view
    }

    private func used(by view: EditorView) throws -> NSRect {
        let layout = try #require(view.textView.layoutManager)
        let container = try #require(view.textView.textContainer)
        layout.ensureLayout(for: container)
        return layout.usedRect(for: container)
    }

    private func fragment(at index: Int, in view: EditorView) throws -> NSRect {
        let layout = try #require(view.textView.layoutManager)
        return layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: index), effectiveRange: nil)
    }

    @Test func aLongLineWrapsAtTheWidthOfTheTabAndKeepsItsColours() async throws {
        let view = try editor("let text = \"\(Self.prose)\"\n", name: "main.swift")
        await view.coloursSettled()

        let used = try used(by: view)
        let line = try fragment(at: 0, in: view).height
        #expect(used.width <= view.contentView.bounds.width)
        #expect(used.height > 5 * line)
        #expect(!view.hasHorizontalScroller)
        #expect(view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: 0, effectiveRange: nil) != nil)
    }

    @Test func narrowingTheTabWrapsTheTextAgain() throws {
        let view = try editor(Self.prose + "\n")
        let wide = try used(by: view).height

        view.frame.size.width = 300
        view.layoutSubtreeIfNeeded()

        let narrow = try used(by: view)
        #expect(narrow.width <= view.contentView.bounds.width)
        #expect(narrow.height > wide)
    }

    /// A mark beside only the first row of a wrapped line would hide that the rest of it changed too.
    @Test func aChangeMarkCoversEveryRowOfAWrappedLine() throws {
        let view = try editor("short\n\(Self.prose)\nend\n")
        view.changeMarks = [
            LineMark(kind: .changed, line: 2, count: 1, oldLines: ["old"]),
            LineMark(kind: .removed, line: 2, count: 0, oldLines: ["gone"]),
        ]
        let ruler = try #require(view.verticalRulerView as? LineNumberRuler)
        _ = try used(by: view)
        let line = (view.text as NSString).range(of: Self.prose)
        let first = try fragment(at: line.location, in: view)
        let last = try fragment(at: NSMaxRange(line), in: view)
        let bottom = ruler.convert(NSPoint(x: 0, y: last.maxY + view.textView.textContainerOrigin.y), from: view.textView).y

        let rects = ruler.markRects().map(\.1)

        #expect(last.minY > first.minY)
        #expect(rects[0].height == last.maxY - first.minY)
        #expect(rects[1].midY == bottom)
    }

    private func unwrapped() -> EditorStyle {
        var settings = EditorSettings()
        settings.wrapsLines = false
        return EditorStyle(settings: settings)
    }

    @Test func wrapOffKeepsALongLineOnOneRowAndScrollsSideways() throws {
        let view = try editor("let text = \"\(Self.prose)\"\nshort\n", name: "main.swift")

        view.apply(unwrapped())

        let end = ("let text = \"\(Self.prose)\"" as NSString).length - 1
        #expect(try used(by: view).width > view.contentView.bounds.width)
        #expect(try fragment(at: end, in: view).minY == fragment(at: 0, in: view).minY)
        #expect(view.hasHorizontalScroller)
    }

    @Test func turningWrapBackOnWrapsAtTheWidthOfTheTab() throws {
        let view = try editor("let text = \"\(Self.prose)\"\n", name: "main.swift")
        view.apply(unwrapped())

        view.apply(EditorStyle())

        #expect(try used(by: view).width <= view.contentView.bounds.width)
        #expect(!view.hasHorizontalScroller)
    }

    /// Laying out a line of megabytes unwrapped froze typing, so such a file wraps whatever the setting says.
    @Test func aLineOverTenThousandCharactersWrapsEvenWithWrapOff() throws {
        let view = try editor(String(repeating: "x", count: EditorView.longLine + 1) + "\n")

        view.apply(unwrapped())

        #expect(try used(by: view).width <= view.contentView.bounds.width)
        #expect(!view.hasHorizontalScroller)
    }
}

@MainActor
struct DiffWrapTests {
    private static let prose = String(repeating: "word ", count: 120)
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    private func file(_ path: String, line: String) throws -> FileDiff {
        try FileDiff(
            change: FileChange(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks("@@ -1 +1 @@\n-a\n+\(line)\n")),
            oldText: "a\n",
            newText: "\(line)\n",
        )
    }

    private func review(_ files: [FileDiff], height: CGFloat = 400) throws -> DiffView {
        let view = DiffView()
        window.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: height)
        window.contentView = view
        view.show(DiffDocument(files: files, more: 0), files: files)
        view.layoutSubtreeIfNeeded()
        let layout = try #require(view.textView.layoutManager)
        try layout.ensureLayout(for: #require(view.textView.textContainer))
        return view
    }

    /// The first and the last row a diff row takes on screen.
    private func rows(of row: Int, in view: DiffView) throws -> (first: NSRect, last: NSRect) {
        let layout = try #require(view.textView.layoutManager)
        let start = view.document.starts[row]
        let end = start + view.document.rows[row].text.utf16.count
        return (
            layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: start), effectiveRange: nil),
            layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: end), effectiveRange: nil),
        )
    }

    @Test func aLongRowWrapsAndShowsItsNumberOnceBesideItsFirstRow() throws {
        let view = try review([file("notes.md", line: Self.prose)])
        let layout = try #require(view.textView.layoutManager)
        let ruler = try #require(view.verticalRulerView as? DiffRuler)
        let added = try rows(of: 3, in: view)

        #expect(try layout.usedRect(for: #require(view.textView.textContainer)).width <= view.contentView.bounds.width)
        #expect(added.last.minY > added.first.minY)
        #expect(!view.hasHorizontalScroller)
        #expect(ruler.labels().map(\.number) == [1, 1])
        #expect(ruler.labels().last?.fragment.minY == added.first.minY)
    }

    @Test func aWrappedRowKeepsItsBackgroundAndItsHeaderBandOnEveryRow() throws {
        let path = String(repeating: "a-long-folder-name/", count: 8) + "notes.md"
        let view = try review([file(path, line: Self.prose)])
        let header = try rows(of: 0, in: view)
        let added = try rows(of: 3, in: view)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = Double(image.pixelsHigh) / view.bounds.height
        func colour(x left: Double, y top: Double) throws -> NSColor {
            let point = view.convert(NSPoint(x: left, y: top + view.textView.textContainerOrigin.y), from: view.textView)
            let row = Int((view.isFlipped ? point.y : view.bounds.height - point.y) * scale)
            return try #require(image.colorAt(x: Int(left * scale), y: row)?.usingColorSpace(.sRGB))
        }
        let background = try #require(NSColor.textBackgroundColor.usingColorSpace(.sRGB)).brightnessComponent

        #expect(header.last.minY > header.first.minY)
        #expect(try colour(x: 590, y: header.last.midY).brightnessComponent > background + 0.03)
        #expect(try colour(x: 2, y: header.last.midY).brightnessComponent > background + 0.03)
        #expect(added.last.minY > added.first.minY)
        let green = try colour(x: 590, y: added.last.midY)
        #expect(green.greenComponent - green.redComponent > 0.03)
    }

    /// Clamping at the first row of a wrapped last line stopped the scroll short, so Next never brought that file up.
    @Test func scrollingToALastFileWhoseLineWrapsBringsItToTheTop() throws {
        let long = String(repeating: Self.prose, count: 6)
        let view = try review([file("a.txt", line: "b"), file("b.md", line: long)], height: 200)

        view.scroll(toFile: 1)

        #expect(view.topFile == 1)
        #expect(view.firstVisibleRow?.kind == .file)
    }

    @Test func wrapOffKeepsALongRowOnOneLineAndItsWashToTheRightEdge() throws {
        let view = try review([file("notes.md", line: Self.prose)])
        var settings = EditorSettings()
        settings.wrapsLines = false

        view.apply(EditorStyle(settings: settings))
        let layout = try #require(view.textView.layoutManager)
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: (view.textView.string as NSString).length))

        let added = try rows(of: 3, in: view)
        #expect(added.last.minY == added.first.minY)
        #expect(view.hasHorizontalScroller)
        #expect(view.textView.frame.width > view.contentView.bounds.width)
    }

    @Test func aShortReviewWithoutWrapStillFillsTheWidth() throws {
        let view = try review([file("notes.md", line: "short")])
        var settings = EditorSettings()
        settings.wrapsLines = false

        view.apply(EditorStyle(settings: settings))
        view.layoutSubtreeIfNeeded()

        #expect(view.textView.frame.width >= view.contentView.bounds.width)
    }
}
