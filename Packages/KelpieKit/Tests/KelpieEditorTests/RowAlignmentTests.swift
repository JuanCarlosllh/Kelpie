import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// Side by side only reads when a line sits beside the line it replaced, so every row must start at the same height on both sides.
@MainActor
struct RowAlignmentTests {
    private static let prose = String(repeating: "word ", count: 40)
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    private struct Sides {
        let old: DiffView
        let new: DiffView
        let alignment: RowAlignment
    }

    private func file(_ patch: String, path: String = "a.txt") throws -> FileDiff {
        try FileDiff(
            change: FileChange(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks(patch)),
            oldText: nil,
            newText: nil,
        )
    }

    private func sides(_ files: [FileDiff], style: EditorStyle = EditorStyle()) throws -> Sides {
        let documents = DiffDocuments(files: files, more: 0)
        let old = DiffView()
        let new = DiffView()
        old.apply(style)
        new.apply(style)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.addSubview(old)
        host.addSubview(new)
        let alignment = RowAlignment(old: old, new: new)
        old.show(documents.old, files: files)
        new.show(documents.new, files: files)
        try resize(Sides(old: old, new: new, alignment: alignment), to: 300)
        return Sides(old: old, new: new, alignment: alignment)
    }

    private func resize(_ sides: Sides, to width: CGFloat) throws {
        sides.old.frame = NSRect(x: 0, y: 0, width: width, height: 400)
        sides.new.frame = NSRect(x: width, y: 0, width: width, height: 400)
        sides.old.layoutSubtreeIfNeeded()
        sides.new.layoutSubtreeIfNeeded()
        sides.alignment.reset()
        for view in [sides.old, sides.new] {
            let layout = try #require(view.textView.layoutManager)
            try layout.ensureLayout(for: #require(view.textView.textContainer))
        }
    }

    private func rect(ofRow row: Int, in view: DiffView) throws -> NSRect {
        let layout = try #require(view.textView.layoutManager)
        return layout.fragments(of: view.document.range(ofRow: row), used: false)
    }

    @Test func theRowAfterALongLineBesideAShortOneStartsLevel() throws {
        let sides = try sides([file("@@ -1,2 +1,2 @@\n-\(Self.prose)\n+short\n end\n")])
        let line = try rect(ofRow: 3, in: sides.new).height

        #expect(try rect(ofRow: 3, in: sides.old).minY == rect(ofRow: 3, in: sides.new).minY)
        #expect(try rect(ofRow: 2, in: sides.new).height >= 2 * line)
    }

    @Test func narrowingTheSidesLevelsTheRowsAgain() throws {
        let sides = try sides([file("@@ -1,2 +1,2 @@\n-\(Self.prose)\n+short\n end\n")])
        let wide = try rect(ofRow: 3, in: sides.new).minY

        try resize(sides, to: 200)

        #expect(try rect(ofRow: 3, in: sides.new).minY > wide)
        #expect(try rect(ofRow: 3, in: sides.old).minY == rect(ofRow: 3, in: sides.new).minY)
    }

    /// The one-line shortcut counts the advance of a digit, which a proportional font's capitals exceed.
    @Test func aProportionalFontMeasuresItsRowsInsteadOfCountingCharacters() throws {
        var settings = EditorSettings()
        settings.fontFamily = "Helvetica"
        let wide = String(repeating: "M", count: 30)
        let sides = try sides([file("@@ -1,2 +1,2 @@\n-\(wide)\n+short\n end\n")], style: EditorStyle(settings: settings))

        #expect(try rect(ofRow: 2, in: sides.old).height > rect(ofRow: 3, in: sides.old).height)
        #expect(try rect(ofRow: 3, in: sides.old).minY == rect(ofRow: 3, in: sides.new).minY)
    }

    /// Emoji come from a fallback font whose lines can be taller than the code font's.
    @Test func anEmojiOnOneSideOnlyKeepsTheRowsLevel() throws {
        let sides = try sides([file("@@ -1,2 +1,2 @@\n-let a = 1\n+let a = \"😀🎉\" // \(Self.prose)\n end\n")])

        #expect(try rect(ofRow: 3, in: sides.old).minY == rect(ofRow: 3, in: sides.new).minY)
    }

    /// A tab reaches at most the next tab stop, so a row counts each tab as a whole stop: eight tabs and ten letters
    /// fit 300 pt as eighteen characters but wrap as forty-two columns.
    @Test(arguments: ["\t\tshort", String(repeating: "\t", count: 8) + "0123456789"])
    func aTabIndentedRowBesideAShortOneKeepsTheRowsLevel(tabbed: String) throws {
        let sides = try sides([file("@@ -1,2 +1,2 @@\n-\(tabbed)\n+short\n end\n")])

        #expect(try rect(ofRow: 2, in: sides.old).height == rect(ofRow: 2, in: sides.new).height)
        #expect(try rect(ofRow: 3, in: sides.old).minY == rect(ofRow: 3, in: sides.new).minY)
    }

    @Test func aFillerTakesTheHeightOfTheLineBesideIt() throws {
        let sides = try sides([file("@@ -1,2 +1 @@\n-\(Self.prose)\n end\n")])

        #expect(sides.new.document.rows[2].kind == DiffRow.Kind.filler)
        #expect(try rect(ofRow: 2, in: sides.new).height == rect(ofRow: 2, in: sides.old).height)
        #expect(try rect(ofRow: 3, in: sides.old).minY == rect(ofRow: 3, in: sides.new).minY)
    }

    /// A header after the first has a gap above it, which must count the same on a side laid out and a side measured.
    @Test func aWrappedPathOfALaterFileKeepsTheRowsBelowLevel() throws {
        let path = String(repeating: "a-long-folder-name/", count: 4) + "notes.txt"
        let sides = try sides([file("@@ -1 +1 @@\n-a\n+b\n"), file("@@ -1 +1 @@\n-c\n+d\n", path: path)])
        let header = sides.new.document.fileRows[1]

        #expect(try rect(ofRow: header + 1, in: sides.old).minY == rect(ofRow: header + 1, in: sides.new).minY)
        #expect(try rect(ofRow: header + 2, in: sides.old).minY == rect(ofRow: header + 2, in: sides.new).minY)
    }

    /// The new side's file row is empty, so its band must still cover the height the wrapped path takes on the old side.
    @Test func aWrappedPathKeepsTheBandOfTheEmptySideOverItsPadding() throws {
        let path = String(repeating: "a-long-folder-name/", count: 4) + "notes.txt"
        let sides = try sides([file("@@ -1 +1 @@\n-a\n+b\n", path: path)])
        let header = try rect(ofRow: 0, in: sides.new)
        let image = try #require(sides.new.bitmapImageRepForCachingDisplay(in: sides.new.bounds))
        sides.new.cacheDisplay(in: sides.new.bounds, to: image)
        let scale = Double(image.pixelsHigh) / sides.new.bounds.height
        func brightness(at top: Double) throws -> Double {
            let point = sides.new.convert(NSPoint(x: 150, y: top + sides.new.textView.textContainerOrigin.y), from: sides.new.textView)
            let row = Int((sides.new.isFlipped ? point.y : sides.new.bounds.height - point.y) * scale)
            return try Double(#require(image.colorAt(x: Int(point.x * scale), y: row)?.usingColorSpace(.sRGB)).brightnessComponent)
        }

        #expect(try rect(ofRow: 1, in: sides.old).minY == rect(ofRow: 1, in: sides.new).minY)
        #expect(header.height >= 2 * DiffView.headerHeight)
        #expect(try abs(brightness(at: header.maxY - 6) - brightness(at: header.minY + 10)) < 0.02)
    }
}
