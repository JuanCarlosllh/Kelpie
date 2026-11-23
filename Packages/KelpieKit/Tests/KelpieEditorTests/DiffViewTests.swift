import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

@MainActor
struct DiffViewTests {
    private static let tab = NSPasteboard.PasteboardType("dev.kelpie.test.tab")
    private static let lines = (1 ... 120).map { "let a\($0) = \($0)\n" }.joined()
    private static let context = (1 ... 120).map { " let a\($0) = \($0)\n" }.joined()

    private func file(_ path: String, _ patch: String, old: String?, new: String?, status: ChangeStatus = .modified) throws -> FileDiff {
        try FileDiff(
            change: FileChange(path: path, previousPath: nil, status: status, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks(patch)),
            oldText: old,
            newText: new,
        )
    }

    /// Three long Swift files, so each can reach the top of the screen.
    private func review() throws -> [FileDiff] {
        try ["a.swift", "b.swift", "c.swift"].map { try file($0, "@@ -1,120 +1,120 @@\n" + Self.context, old: Self.lines, new: Self.lines) }
    }

    private func view(_ files: [FileDiff], more: Int = 0) -> DiffView {
        let view = DiffView()
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        view.layoutSubtreeIfNeeded()
        view.show(DiffDocument(files: files, more: more), files: files)
        return view
    }

    private func colour(at index: Int, in view: DiffView) -> NSColor? {
        view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil) as? NSColor
    }

    /// Theme colours are new dynamic objects, so a kind is matched by what it draws in both modes.
    private func isColoured(_ index: Int, as kind: HighlightKind, in view: DiffView) -> Bool {
        drawn(colour(at: index, in: view)) == drawn(view.style.colours.color(for: kind))
    }

    private func start(of row: Int, in view: DiffView) -> Int {
        view.document.starts[row]
    }

    @Test func aKeywordColoursOnTheRemovedAndTheAddedLineButNotInTheText() async throws {
        let view = try view([file("a.swift", "@@ -1 +1 @@\n-let a = 1\n+var a = 1\n", old: "let a = 1\n", new: "var a = 1\n")])
        await view.coloursSettled()

        #expect(isColoured(start(of: 2, in: view), as: .keyword, in: view))
        #expect(isColoured(start(of: 3, in: view), as: .keyword, in: view))
        let stored = view.textView.textStorage?.attribute(.foregroundColor, at: start(of: 2, in: view), effectiveRange: nil) as? NSColor
        #expect(drawn(stored) != drawn(view.style.colours.color(for: .keyword)))
        #expect(!view.textView.isEditable)
    }

    @Test func scrollingToAFileBringsItsRowToTheTopAndReportsIt() throws {
        let view = try view(review())
        var reported: [Int?] = []
        view.onTopFileChange = { reported.append($0) }

        view.scroll(toFile: 1)

        #expect(view.topFile == 1)
        #expect(view.firstVisibleRow?.kind == .file)
        #expect(reported == [1])
        #expect(view.textView.layoutManager?.allowsNonContiguousLayout == true)
    }

    /// Only a file too short to reach the top needs the end of the review, so a scroll lays out no further than a screen below its row.
    @Test func scrollingToAnEarlyFileOfALongReviewLeavesTheRestUnlaid() throws {
        let files = try (1 ... 20).map { try file("f\($0).swift", "@@ -1,120 +1,120 @@\n" + Self.context, old: nil, new: nil) }
        let view = view(files)

        view.scroll(toFile: 1)

        #expect(view.firstVisibleRow?.file == 1)
        #expect(try #require(view.textView.layoutManager).firstUnlaidCharacterIndex() < start(of: view.document.fileRows[3], in: view))
    }

    /// While the agent edits, a file above the screen grows, and the line being read stays at the top.
    @Test func aReloadKeepsTheTopLineByFileAndLine() throws {
        var files = try review()
        let view = view(files)
        view.textView.scrollRangeToVisible(NSRange(location: start(of: view.document.fileRows[1] + 60, in: view), length: 0))
        let before = try #require(view.firstVisibleRow)
        files[0] = try file(
            "a.swift",
            "@@ -0,0 +1,2 @@\n+let x = 0\n+let y = 0\n@@ -1,120 +3,120 @@\n" + Self.context,
            old: Self.lines,
            new: "let x = 0\nlet y = 0\n" + Self.lines,
        )

        view.show(DiffDocument(files: files, more: 0), files: files)

        let after = try #require(view.firstVisibleRow)
        #expect(view.topFile == 1)
        #expect(after.oldNumber == before.oldNumber)
        #expect(after.newNumber == before.newNumber)
    }

    @Test func aReloadKeepsTheSelectionAndColoursOfFilesThatDidNotChange() async throws {
        var files = try review()
        let view = view(files)
        await view.coloursSettled()
        view.scroll(toFile: 2)
        let selected = NSRange(location: start(of: view.document.fileRows[2] + 5, in: view), length: 8)
        view.textView.setSelectedRange(selected)
        let text = (view.textView.string as NSString).substring(with: selected)
        files[0] = try file("a.swift", "@@ -1 +1,2 @@\n let a1 = 1\n+let b = 2\n", old: Self.lines, new: "let a1 = 1\nlet b = 2\n")

        view.show(DiffDocument(files: files, more: 0), files: files)

        let moved = view.textView.selectedRange()
        #expect(moved.location != selected.location)
        #expect((view.textView.string as NSString).substring(with: moved) == text)
        #expect(isColoured(start(of: view.document.fileRows[2] + 2, in: view), as: .keyword, in: view))
    }

    // Catches: a live refresh painting every unchanged file of a large review in one go, which stalled the app.
    @Test func aReloadPaintsTheKeptColoursOfAFileOffScreenAMomentLater() async throws {
        var files = try review()
        let view = view(files)
        await view.coloursSettled()
        files[0] = try file("a.swift", "@@ -1 +1,2 @@\n let a1 = 1\n+let b = 2\n", old: Self.lines, new: "let a1 = 1\nlet b = 2\n")

        view.show(DiffDocument(files: files, more: 0), files: files)

        let offScreen = start(of: view.document.fileRows[2] + 2, in: view)
        #expect(!isColoured(offScreen, as: .keyword, in: view))
        await view.coloursSettled()
        #expect(isColoured(offScreen, as: .keyword, in: view))
    }

    @Test func anEqualReviewIsNotShownAgain() async throws {
        let files = try review()
        let view = view(files)
        await view.coloursSettled()
        let marker = NSRange(location: start(of: 3, in: view), length: 3)
        view.textView.layoutManager?.addTemporaryAttribute(.underlineStyle, value: 1, forCharacterRange: marker)

        view.show(DiffDocument(files: files, more: 0), files: files)

        let underline = view.textView.layoutManager?.temporaryAttribute(.underlineStyle, atCharacterIndex: marker.location, effectiveRange: nil)
        #expect(underline as? Int == 1)
    }

    /// The link holds the file's index, never a URL, and only the tab decides what loading it means.
    @Test func theLinkOfALeftOutFileAsksForThatFile() throws {
        let left = FileDiff(
            change: FileChange(path: "big.txt", previousPath: nil, status: .added, additions: 9, deletions: 0),
            body: .leftOut,
            oldText: nil,
            newText: nil,
        )
        let view = try view([file("a.swift", "@@ -1 +1 @@\n-a\n+b\n", old: "a\n", new: "b\n"), left])
        var asked: [Int] = []
        view.onShowFile = { asked.append($0) }
        let note = view.document.fileRows[1] + 1
        let end = start(of: note, in: view) + view.document.rows[note].text.utf16.count

        let link = view.textView.textStorage?.attribute(.link, at: end - 1, effectiveRange: nil)
        _ = try view.textView(view.textView, clickedOnLink: #require(link), at: end - 1)

        #expect(link as? Int == 1)
        #expect(asked == [1])
    }

    @Test func theRulerNumbersNeitherFileNorNoteRows() throws {
        let binary = FileDiff(
            change: FileChange(path: "b.bin", previousPath: nil, status: .added, additions: nil, deletions: nil),
            body: .binary,
            oldText: nil,
            newText: nil,
        )
        let view = try view([file("a.swift", "@@ -1 +1 @@\n x\n", old: "x\n", new: "x\n"), binary])
        let ruler = try #require(view.verticalRulerView as? DiffRuler)
        let layout = try #require(view.textView.layoutManager)
        func top(of row: Int) -> CGFloat {
            layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: start(of: row, in: view)), effectiveRange: nil).minY
        }

        #expect(ruler.labels().map(\.fragment.minY) == [top(of: 2), top(of: 2)])
        #expect(ruler.labels().map(\.number) == [1, 1])
    }

    /// A side shows only its own numbers, so its gutter holds one column.
    @Test func aSidesRulerHasOneColumnOfItsOwnNumbers() throws {
        let files = try [file("a.swift", "@@ -1,2 +1,2 @@\n-a\n+b\n c\n", old: "a\nc\n", new: "b\nc\n")]
        let unified = view(files)
        let side = DiffView()
        side.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        side.layoutSubtreeIfNeeded()
        side.show(DiffDocuments(files: files, more: 0).new, files: files)
        let ruler = try #require(side.verticalRulerView as? DiffRuler)
        let both = try #require(unified.verticalRulerView as? DiffRuler)

        #expect(ruler.labels().map(\.number) == [1, 2])
        #expect(Set(ruler.labels().map(\.right)).count == 1)
        #expect(ruler.ruleThickness < both.ruleThickness)
    }

    @Test func endingTheViewStopsItsColouring() async throws {
        let view = try view(review())

        view.end()
        await view.coloursSettled()

        let starts = view.document.fileRows.map { start(of: $0 + 2, in: view) }
        #expect(starts.allSatisfy { colour(at: $0, in: view) == nil })
    }

    @Test func aTabDraggedOverTheDiffGoesToThePaneThatTakesIt() throws {
        let host = NSView()
        host.registerForDraggedTypes([Self.tab])
        let view = try view([file("a.swift", "@@ -1 +1 @@\n-a\n+b\n", old: "a\n", new: "b\n")])
        host.addSubview(view)

        #expect(view.dragHost(for: [Self.tab]) === host)
    }
}

/// A short added line must read as a whole green row, and a file row as a whole band, so backgrounds reach the right edge.
@MainActor
struct DiffRenderTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 200), styleMask: [.titled], backing: .buffered, defer: false)

    private func rightEdge(of files: [FileDiff], counting matches: (NSColor) -> Bool) throws -> Int {
        let view = DiffView()
        window.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        window.contentView = view
        view.show(DiffDocument(files: files, more: 0), files: files)
        view.layoutSubtreeIfNeeded()
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let edge = (image.pixelsWide - 20) ..< image.pixelsWide
        return edge.reduce(0) { count, column in
            count + (0 ..< image.pixelsHigh).count { row in
                guard let colour = image.colorAt(x: column, y: row)?.usingColorSpace(.sRGB) else { return false }
                return matches(colour)
            }
        }
    }

    @Test func anAddedLineIsGreenAcrossTheWholeWidth() throws {
        let diff = try FileDiff(
            change: FileChange(path: "a.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks("@@ -1 +1 @@\n-a\n+b\n")),
            oldText: "a\n",
            newText: "b\n",
        )
        #expect(try rightEdge(of: [diff]) { $0.greenComponent - $0.redComponent > 0.03 } > 0)
    }

    @Test func aFileRowIsABandAcrossTheWholeWidth() throws {
        let binary = FileDiff(
            change: FileChange(path: "b.bin", previousPath: nil, status: .added, additions: nil, deletions: nil),
            body: .binary,
            oldText: nil,
            newText: nil,
        )
        let background = try #require(NSColor.textBackgroundColor.usingColorSpace(.sRGB))
        let lighter = try rightEdge(of: [binary]) { $0.brightnessComponent > background.brightnessComponent + 0.02 }
        #expect(lighter > 0)
    }

    /// Files must stand apart, so each header is a tall band from edge to edge, gutter included, with a gap before it.
    @Test func aFileHeaderIsATallBandFromEdgeToEdgeAfterAGap() throws {
        let files = try ["a.txt", "b.txt"].map { path in
            try FileDiff(
                change: FileChange(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 1),
                body: .hunks(PatchParser.hunks("@@ -1 +1 @@\n-a\n+b\n")),
                oldText: "a\n",
                newText: "b\n",
            )
        }
        let view = DiffView()
        window.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        window.contentView = view
        view.show(DiffDocument(files: files, more: 0), files: files)
        view.layoutSubtreeIfNeeded()
        let layout = try #require(view.textView.layoutManager)
        try layout.ensureLayout(for: #require(view.textView.textContainer))
        let second = view.document.starts[view.document.fileRows[1]]
        let glyph = layout.glyphIndexForCharacter(at: second)
        let header = layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
        let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let code = layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: view.document.starts[2]), effectiveRange: nil)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = Double(image.pixelsHigh) / view.bounds.height
        func brightness(x left: Double, y top: Double) -> Double {
            let point = view.convert(NSPoint(x: left, y: top + view.textView.textContainerOrigin.y), from: view.textView)
            let row = Int((view.isFlipped ? point.y : view.bounds.height - point.y) * scale)
            return Double(image.colorAt(x: Int(left * scale), y: row)?.usingColorSpace(.sRGB)?.brightnessComponent ?? 0)
        }
        let background = brightness(x: 2, y: code.midY)

        #expect(header.height >= code.height + 8)
        #expect(header.minY - fragment.minY >= 8)
        #expect(brightness(x: 590, y: header.midY) > background + 0.03)
        #expect(brightness(x: 2, y: header.midY) > background + 0.03)
        #expect(abs(brightness(x: 590, y: (fragment.minY + header.minY) / 2) - background) < 0.02)
    }
}

/// A changed word must stand out from the rest of its changed line, also where the line wraps.
@MainActor
struct DiffWordMarkTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.titled], backing: .buffered, defer: false)

    private func review(old: String, new: String) throws -> DiffView {
        let diff = try FileDiff(
            change: FileChange(path: "a.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks("@@ -1 +1 @@\n-\(old)\n+\(new)\n")),
            oldText: "\(old)\n",
            newText: "\(new)\n",
        )
        let view = DiffView()
        window.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        window.contentView = view
        view.show(DiffDocument(files: [diff], more: 0), files: [diff])
        view.layoutSubtreeIfNeeded()
        let layout = try #require(view.textView.layoutManager)
        try layout.ensureLayout(for: #require(view.textView.textContainer))
        return view
    }

    private func glyphRect(ofCharacter offset: Int, inRow row: Int, of view: DiffView) throws -> NSRect {
        let layout = try #require(view.textView.layoutManager)
        let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: view.document.starts[row] + offset, length: 1), actualCharacterRange: nil)
        return try layout.boundingRect(forGlyphRange: glyphs, in: #require(view.textView.textContainer))
    }

    /// How much greener than red the screen is just inside the top of a character, above its ink.
    private func greenness(ofCharacter offset: Int, inRow row: Int, of view: DiffView) throws -> Double {
        let rect = try glyphRect(ofCharacter: offset, inRow: row, of: view)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = Double(image.pixelsHigh) / view.bounds.height
        let origin = view.textView.textContainerOrigin
        let point = view.convert(NSPoint(x: rect.midX + origin.x, y: rect.minY + 1 + origin.y), from: view.textView)
        let row = Int((view.isFlipped ? point.y : view.bounds.height - point.y) * scale)
        let colour = try #require(image.colorAt(x: Int(point.x * scale), y: row)?.usingColorSpace(.sRGB))
        return colour.greenComponent - colour.redComponent
    }

    @Test func aChangedWordIsGreenerThanTheRestOfItsAddedRow() throws {
        let view = try review(old: "let a = 1", new: "var a = 1")

        #expect(try greenness(ofCharacter: 0, inRow: 3, of: view) > greenness(ofCharacter: 4, inRow: 3, of: view) + 0.05)
    }

    @Test func aChangedSpanThatWrapsIsMarkedOnEveryRowItTakes() throws {
        let kept = String(repeating: "same ", count: 40)
        let changed = (1 ... 25).map { "w\($0)" }.joined(separator: " ")
        let view = try review(old: kept + "x", new: kept + changed)
        let first = kept.utf16.count
        let last = first + changed.utf16.count - 1
        let unchanged = try greenness(ofCharacter: 0, inRow: 3, of: view)

        #expect(try glyphRect(ofCharacter: last, inRow: 3, of: view).minY > glyphRect(ofCharacter: first, inRow: 3, of: view).minY)
        #expect(try greenness(ofCharacter: first, inRow: 3, of: view) > unchanged + 0.05)
        #expect(try greenness(ofCharacter: last, inRow: 3, of: view) > unchanged + 0.05)
    }
}
