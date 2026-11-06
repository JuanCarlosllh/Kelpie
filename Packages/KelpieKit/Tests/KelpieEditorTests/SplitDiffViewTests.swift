import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// A split review reads as one review: both sides scroll together, report one top file, and colour from their own file.
@MainActor
struct SplitDiffViewTests {
    private static let lines = (1 ... 120).map { "let a\($0) = \($0)\n" }.joined()
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 300), styleMask: [.titled], backing: .buffered, defer: false)

    private func file(_ path: String, _ patch: String, old: String?, new: String?) throws -> FileDiff {
        try FileDiff(
            change: FileChange(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks(patch)),
            oldText: old,
            newText: new,
        )
    }

    /// Three long Swift files whose first line changed, so each can reach the top of the screen.
    private func review() throws -> [FileDiff] {
        let patch = "@@ -1,120 +1,120 @@\n-let a1 = 1\n+var a1 = 1\n" + (2 ... 120).map { " let a\($0) = \($0)\n" }.joined()
        let new = "var a1 = 1\n" + (2 ... 120).map { "let a\($0) = \($0)\n" }.joined()
        return try ["a.swift", "b.swift", "c.swift"].map { try file($0, patch, old: Self.lines, new: new) }
    }

    private func split(_ files: [FileDiff], width: CGFloat = 800) -> SplitDiffView {
        let view = SplitDiffView()
        view.frame = NSRect(x: 0, y: 0, width: width, height: 300)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        view.show(DiffDocuments(files: files, more: 0), files: files)
        return view
    }

    private func colour(at row: Int, in side: DiffView) -> NSColor? {
        side.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: side.document.starts[row], effectiveRange: nil) as? NSColor
    }

    /// Theme colours are new dynamic objects, so a kind is matched by what it draws in both modes.
    private func isColoured(_ row: Int, as kind: HighlightKind, in side: DiffView) -> Bool {
        drawn(colour(at: row, in: side)) == drawn(side.style.colours.color(for: kind))
    }

    @Test func scrollingToAFileBringsItToTheTopOfBothSidesAndReportsIt() throws {
        let view = try split(review())
        var reported: [Int?] = []
        view.onTopFileChange = { reported.append($0) }

        view.scroll(toFile: 2)

        #expect(view.topFile == 2)
        #expect(reported.last == 2)
        #expect(view.old.topRow?.row == view.new.document.fileRows[2])
        #expect(view.new.topRow?.row == view.new.document.fileRows[2])
    }

    @Test func scrollingEitherSideMovesTheOtherToTheSameRowAndOffset() throws {
        let view = try split(review())

        view.old.scroll(toRow: 150, offset: 3)
        let afterOld = (old: view.old.topRow, new: view.new.topRow)
        view.new.scroll(toRow: 40, offset: 0)

        #expect(afterOld.old?.row == 150)
        #expect(afterOld.new?.row == 150)
        #expect(afterOld.new?.offset == afterOld.old?.offset)
        #expect(view.old.topRow?.row == 40)
    }

    @Test func onlyTheNewSideHasAScroller() throws {
        let view = try split(review())

        #expect(!view.old.hasVerticalScroller)
        #expect(view.new.hasVerticalScroller)
    }

    /// The old side numbers a context line by the old file, so its colours must come from the old file.
    @Test func eachSideColoursFromItsOwnFile() async throws {
        let patch = "@@ -1,2 +1,3 @@\n+// note\n let a = 1\n-let b = 2\n+var b = 2\n"
        let view = try split([file("a.swift", patch, old: "let a = 1\nlet b = 2\n", new: "// note\nlet a = 1\nvar b = 2\n")])

        await view.coloursSettled()

        #expect(view.old.document.rows.map(\.kind) == [.file, .header, .filler, .context, .removed])
        #expect(isColoured(3, as: .keyword, in: view.old))
        #expect(isColoured(2, as: .comment, in: view.new))
        #expect(isColoured(4, as: .keyword, in: view.new))
    }

    @Test func theLinkOfALeftOutFileOnTheOldSideAsksForThatFile() throws {
        let left = FileDiff(
            change: FileChange(path: "big.txt", previousPath: nil, status: .added, additions: 9, deletions: 0),
            body: .leftOut,
            oldText: nil,
            newText: nil,
        )
        let view = split([left])
        var asked: [Int] = []
        view.onShowFile = { asked.append($0) }
        let note = view.old.document.fileRows[0] + 1
        let end = view.old.document.starts[note] + view.old.document.rows[note].text.utf16.count

        let link = view.old.textView.textStorage?.attribute(.link, at: end - 1, effectiveRange: nil)
        _ = try view.old.textView(view.old.textView, clickedOnLink: #require(link), at: end - 1)

        #expect(asked == [0])
    }

    /// Twenty files of short and wrapped lines, so a row deep in the review sits below thousands of others.
    private func largeReview() throws -> [FileDiff] {
        let long = String(repeating: "argument, ", count: 9)
        let body = (1 ... 120).map { "-let old\($0) = call(\(long))\n+let new\($0) = 1\n let same\($0) = 2\n" }.joined()
        return try (1 ... 20).map { try file("f\($0).swift", "@@ -1,240 +1,240 @@\n" + body, old: nil, new: nil) }
    }

    /// The rows on screen and their tops below the top of the screen.
    private func screen(of side: DiffView) throws -> [(row: Int, top: CGFloat)] {
        let first = try #require(side.firstVisibleIndex)
        let layout = try #require(side.textView.layoutManager)
        return (first ..< min(first + 12, side.document.rows.count)).map { row in
            let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: side.document.starts[row]), effectiveRange: nil)
            return (row, fragment.minY + side.textView.textContainerOrigin.y - side.textView.visibleRect.minY)
        }
    }

    /// A drag changes the width many times a second, so a step lays out the row at the top and leaves the thousands above it.
    @Test func aWidthStepKeepsTheTopRowAndLaysOutNothingAboveIt() throws {
        let view = try split(largeReview())
        view.scroll(toFile: 15)
        let top = try #require(view.new.topRow)

        view.setFrameSize(NSSize(width: 700, height: 300))
        view.layoutSubtreeIfNeeded()

        #expect(view.new.topRow?.row == top.row)
        #expect(view.old.topRow?.row == top.row)
        for side in [view.old, view.new] {
            #expect(try #require(side.textView.layoutManager).firstUnlaidCharacterIndex() < side.document.starts[top.row])
        }
    }

    /// TextKit only estimates where rows it has not laid out sit, so once the width rests both sides lay out through
    /// the top row, and scrolling up then moves both sides by the same rows without a jump.
    @Test func onceTheWidthRestsScrollingUpKeepsBothSidesLevel() async throws {
        let view = try split(largeReview())
        view.scroll(toFile: 15)
        let top = try #require(view.new.topRow)
        for width in stride(from: 780.0, through: 600.0, by: -20) {
            view.setFrameSize(NSSize(width: width, height: 300))
            view.layoutSubtreeIfNeeded()
        }

        await view.resizeSettled()

        #expect(view.new.topRow?.row == top.row)
        for side in [view.old, view.new] {
            #expect(try #require(side.textView.layoutManager).firstUnlaidCharacterIndex() >= side.document.starts[top.row])
        }
        for _ in 1 ... 150 {
            let before = try screen(of: view.new)
            view.new.contentView.scroll(to: NSPoint(x: 0, y: view.new.contentView.bounds.minY - 74))
            view.new.reflectScrolledClipView(view.new.contentView)
            let after = try screen(of: view.new)
            let moved = try #require(after.first { row in before.contains { $0.row == row.row } })
            #expect(moved.top - 74 == before.first { $0.row == moved.row }?.top)
            #expect(try screen(of: view.old).map(\.row) == after.map(\.row))
            #expect(try screen(of: view.old).map(\.top) == after.map(\.top))
        }
    }

    /// Lines longer than a column on both sides make every row measured, the worst case for alignment.
    /// Each layout runs three times on fresh views, alternating, and the fastest runs compare, so a busy machine cannot fail it.
    @Test func aLargeSplitReviewScrollsToItsLastFileWithinThreeTimesTheUnifiedTime() throws {
        let long = String(repeating: "argument, ", count: 8)
        let body = (1 ... 500).map { "-let old\($0) = call(\(long))\n" }.joined() + (1 ... 500).map { "+let new\($0) = call(\(long))\n" }.joined()
        let files = try (1 ... 20).map { try file("f\($0).swift", "@@ -1,500 +1,500 @@\n" + body, old: nil, new: nil) }
        let documents = DiffDocuments(files: files, more: 0)
        func time(_ make: () -> any ReviewSurface) -> Duration {
            let view = make()
            view.frame = NSRect(x: 0, y: 0, width: 800, height: 300)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            return ContinuousClock().measure {
                view.show(documents, files: files)
                view.scroll(toFile: 19)
            }
        }
        var unified: [Duration] = []
        var split: [Duration] = []
        var shown: SplitDiffView?

        for _ in 1 ... 3 {
            unified.append(time { DiffView() })
            split.append(time {
                let view = SplitDiffView()
                shown = view
                return view
            })
        }

        #expect(documents.unified.rows.count >= 20000)
        #expect(shown?.topFile == 19)
        #expect(try #require(split.min()) <= #require(unified.min()) * 3)
    }

    @Test func aLargerFontKeepsBothSidesRowForRow() throws {
        let long = String(repeating: "word ", count: 40)
        let files = try [file("a.txt", "@@ -1,2 +1,2 @@\n-\(long)\n+short\n end\n", old: nil, new: nil)]
        let view = split(files)
        var settings = EditorSettings()
        settings.fontSize = 20

        view.apply(EditorStyle(settings: settings))

        for side in [view.old, view.new] {
            try #require(side.textView.layoutManager).ensureLayout(forCharacterRange: NSRange(location: 0, length: (side.textView.string as NSString).length))
        }
        let top = { (side: DiffView) in side.textView.layoutManager?.fragments(of: side.document.range(ofRow: 3), used: false).minY }
        #expect(top(view.old) == top(view.new))
        #expect(view.old.textView.font?.pointSize == 20)
    }

    @Test func withoutWrapBothSidesStayRowForRowAndTheLongSideScrollsSideways() throws {
        let long = String(repeating: "word ", count: 40)
        let view = try split([file("a.txt", "@@ -1,2 +1,2 @@\n-\(long)\n+short\n end\n", old: nil, new: nil)])
        var settings = EditorSettings()
        settings.wrapsLines = false

        view.apply(EditorStyle(settings: settings))

        let top = { (side: DiffView, row: Int) in side.textView.layoutManager?.fragments(of: side.document.range(ofRow: row), used: false) }
        #expect(top(view.old, 3)?.minY == top(view.new, 3)?.minY)
        #expect(top(view.old, 2)?.height == top(view.old, 3)?.height)
        #expect(view.old.textView.frame.width > view.old.contentView.bounds.width)
    }

    /// A long removed line and a short added one, then enough context to scroll down. Old numbers near 10,000 make its gutter wider.
    private func longLine(_ long: String = String(repeating: "word ", count: 80)) throws -> [FileDiff] {
        try [file("a.txt", "@@ -9990,60 +1,60 @@\n-\(long)\n+short\n" + (2 ... 60).map { " line \($0)\n" }.joined(), old: nil, new: nil)]
    }

    /// Legacy scrollers resize the clip view on each tile, which AppKit answers by sizing the text down to its own lines.
    private func unwrapped(_ scrollers: NSScroller.Style, wraps: Bool = false) throws -> SplitDiffView {
        let view = try split(longLine())
        view.old.scrollerStyle = scrollers
        view.new.scrollerStyle = scrollers
        var settings = EditorSettings()
        settings.wrapsLines = wraps
        view.apply(EditorStyle(settings: settings))
        return view
    }

    private func scrollSideways(_ side: DiffView, to column: CGFloat) {
        side.contentView.scroll(to: NSPoint(x: column - side.contentView.contentInsets.left, y: side.contentView.bounds.minY))
    }

    /// The columns of the text, not the origins of the clip views, match, because each gutter covers its own width.
    @Test(arguments: [NSScroller.Style.overlay, .legacy])
    func scrollingEitherSideSidewaysMovesTheOtherToTheSameColumn(scrollers: NSScroller.Style) throws {
        let view = try unwrapped(scrollers)

        scrollSideways(view.old, to: 120)
        let afterOld = view.new.sidewaysOffset
        scrollSideways(view.new, to: 40)

        #expect(view.old.contentView.contentInsets.left > view.new.contentView.contentInsets.left)
        #expect(afterOld == 120)
        #expect(view.old.sidewaysOffset == 40)
    }

    /// The short side reaches as far as the long one, so neither stops short and pulls the other back.
    @Test(arguments: [NSScroller.Style.overlay, .legacy])
    func theShortSideScrollsSidewaysAsFarAsTheLongSide(scrollers: NSScroller.Style) throws {
        let view = try unwrapped(scrollers)
        let end = view.old.textView.frame.width - view.old.contentView.bounds.width

        view.old.contentView.scroll(to: NSPoint(x: end, y: 0))

        #expect(view.old.sidewaysOffset > 1000)
        #expect(view.new.sidewaysOffset == view.old.sidewaysOffset)
        #expect(Double(view.new.sidewaysOffset) == Double(view.new.textView.frame.width - view.new.textWidth))
    }

    @Test(arguments: [NSScroller.Style.overlay, .legacy])
    func scrollingDownKeepsBothSidesAtTheSameColumn(scrollers: NSScroller.Style) throws {
        let view = try unwrapped(scrollers)
        scrollSideways(view.new, to: 90)

        view.new.scroll(toRow: 30, offset: 0)

        #expect(view.old.topRow?.row == 30)
        #expect(view.old.sidewaysOffset == 90)
        #expect(view.new.sidewaysOffset == 90)
    }

    /// Text as wide as the screen still slides by its gutter, so both sides keep the wider side's slack.
    @Test(arguments: [NSScroller.Style.overlay, .legacy])
    func aReviewWithoutLongLinesTakesBackTheSharedReach(scrollers: NSScroller.Style) throws {
        let view = try unwrapped(scrollers)
        scrollSideways(view.old, to: 120)
        let short = try longLine("brief")

        view.show(DiffDocuments(files: short, more: 0), files: short)

        let reach = view.new.textView.frame.width - view.new.textWidth
        #expect(reach < 100)
        for side in [view.old, view.new] {
            #expect(side.textView.frame.width - side.textWidth == reach)
            #expect(side.sidewaysOffset <= reach)
        }
    }

    @Test(arguments: [NSScroller.Style.overlay, .legacy])
    func wrappedSidesNeverScrollSideways(scrollers: NSScroller.Style) throws {
        let view = try unwrapped(scrollers, wraps: true)

        view.new.scroll(toRow: 30, offset: 0)

        for side in [view.old, view.new] {
            #expect(side.textView.frame.width <= side.textWidth)
            #expect(side.sidewaysOffset == 0)
        }
    }
}
