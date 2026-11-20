import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

@MainActor
struct MarkdownViewTests {
    /// Thirty sections, each taller than the screen, so any of them can reach the top.
    private static func sections(renaming twenty: String = "Section 20", above: String = "") -> String {
        above + (1 ... 30).map { index in
            "## \(index == 20 ? twenty : "Section \(index)")\n\n" + (1 ... 8).map { "Paragraph \($0) of section \(index).\n\n" }.joined()
        }.joined()
    }

    private func view(_ markdown: String, width: Double = 600) -> MarkdownView {
        let view = MarkdownView()
        view.frame = NSRect(x: 0, y: 0, width: width, height: 200)
        view.layoutSubtreeIfNeeded()
        view.show(MarkdownText.build(markdown, path: "/tmp/reader.md"))
        return view
    }

    private func top(of view: MarkdownView) -> Double {
        view.contentView.bounds.minY
    }

    private func width(of view: MarkdownView) -> Double? {
        view.textView.textContainer.map { Double($0.size.width) }
    }

    @Test func aWidePaneCentresAColumnOfLimitedWidth() {
        let view = view("# Title\n\nText.", width: 1200)

        #expect(width(of: view) == MarkdownStyle.column(.medium))
        #expect(Double(view.textView.textContainerOrigin.x) == (Double(view.contentSize.width) - MarkdownStyle.column(.medium)) / 2)
        #expect(view.textView.usesFindBar)
        #expect(!view.textView.isEditable)
    }

    @Test func aNarrowPaneUsesItsWidthLessTheMargins() {
        let view = view("# Title\n\nText.", width: 500)

        #expect(Double(view.textView.textContainerInset.width) == MarkdownStyle.margin)
        #expect(width(of: view) == Double(view.contentSize.width) - 2 * MarkdownStyle.margin)
    }

    @Test func aResizeCentresTheColumnAgain() {
        let view = view("# Title\n\nText.", width: 1200)

        view.frame.size.width = 900
        view.layoutSubtreeIfNeeded()

        #expect(width(of: view) == MarkdownStyle.column(.medium))
        #expect(Double(view.textView.textContainerOrigin.x) == (Double(view.contentSize.width) - MarkdownStyle.column(.medium)) / 2)
    }

    @Test(arguments: [MarkdownWidth.narrow, .medium, .wide])
    func eachWidthButFullLimitsTheColumn(choice: MarkdownWidth) {
        let view = view("# Title\n\nText.", width: 1400)

        view.width = choice

        #expect(width(of: view) == MarkdownStyle.column(choice))
        #expect(Double(view.textView.textContainerOrigin.x) == (Double(view.contentSize.width) - MarkdownStyle.column(choice)) / 2)
    }

    @Test func fullWidthFillsThePaneLessItsMargins() {
        let view = view("# Title\n\nText.", width: 1400)

        view.width = .full

        #expect(width(of: view) == Double(view.contentSize.width) - 2 * MarkdownStyle.margin)
    }

    /// A narrower column wraps every paragraph again, and the section being read must not slide away.
    @Test func aWidthChangeKeepsTheHeadingAtTheTopAndTheDistanceFromIt() {
        let paragraph = String(repeating: "A line of words long enough to wrap at any of the widths. ", count: 12)
        let view = view((1 ... 30).map { "## Section \($0)\n\n\(paragraph)\n\n" }.joined(), width: 1400)
        view.scroll(toHeading: "section-20")
        let below = top(of: view) + 30
        view.contentView.scroll(to: NSPoint(x: 0, y: below))
        let offset = below - view.y(ofHeading: "section-20")
        let before = view.y(ofHeading: "section-20")

        view.width = .narrow

        #expect(view.y(ofHeading: "section-20") != before)
        #expect(view.topHeading == "section-20")
        #expect(abs(top(of: view) - view.y(ofHeading: "section-20") - offset) < 1)
    }

    /// A table sat as close to the text around it as a paragraph sits to the next one, so it looked cramped.
    @Test func aTableStandsFurtherFromTheTextAroundItThanParagraphsDo() throws {
        let view = view("Before.\n\n| Head |\n|---|\n| cell |\n\nAfter.\n\nLast.")
        let paragraphs = try Double(rect(of: "Last", in: view).minY - rect(of: "After", in: view).maxY)
        let cell = MarkdownStyle.cellPadding.height + 1
        let above = try Double(rect(of: "Head", in: view).minY - rect(of: "Before", in: view).maxY) - cell
        let below = try Double(rect(of: "After", in: view).minY - rect(of: "cell", in: view).maxY) - cell

        #expect(above >= paragraphs + MarkdownStyle.tableMargin - 0.5, "\(above) above against \(paragraphs)")
        #expect(below >= paragraphs + MarkdownStyle.tableMargin - 0.5, "\(below) below against \(paragraphs)")
    }

    /// Non-contiguous layout lost the height of code blocks and tables once the column moved, so lines piled up on each other.
    @Test func aResizeKeepsEveryLineInItsPlace() throws {
        let view = view("```\ncode\n```\n\n| A |\n|---|\n| b |\n\n" + Self.sections(), width: 1200)
        let before = try rect(of: "Section 20", in: view).minY

        view.frame.size.width = 1100
        view.layoutSubtreeIfNeeded()

        #expect(try Double(rect(of: "Section 20", in: view).minY) == Double(before))
    }

    @Test func scrollingToAHeadingBringsItToTheTopAndReportsIt() {
        let view = view(Self.sections())
        var reported: [String?] = []
        view.onTopHeadingChange = { reported.append($0) }

        view.scroll(toHeading: "section-20")

        #expect(view.topHeading == "section-20")
        #expect(reported == ["section-20"])
        #expect(top(of: view) > 0)
    }

    @Test func anUnknownHeadingOpensAtTheTop() {
        let view = view(Self.sections())

        view.scroll(toHeading: "no-such-heading")

        #expect(top(of: view) == 0)
    }

    /// While an agent writes the plan, text above the screen grows, and the section being read stays where it was.
    @Test func aReloadKeepsTheHeadingAtTheTopAndTheDistanceFromIt() {
        let view = view(Self.sections())
        view.scroll(toHeading: "section-20")
        let below = top(of: view) + 30
        view.contentView.scroll(to: NSPoint(x: 0, y: below))
        let offset = below - view.y(ofHeading: "section-20")

        view.show(MarkdownText.build(Self.sections(above: "# Added\n\nA new opening paragraph.\n\n"), path: "/tmp/reader.md"))

        #expect(view.topHeading == "section-20")
        #expect(abs(top(of: view) - view.y(ofHeading: "section-20") - offset) < 1)
    }

    @Test func aRenamedHeadingKeepsTheScreenWhereItWas() {
        let view = view(Self.sections())
        view.scroll(toHeading: "section-20")
        let before = top(of: view)

        view.show(MarkdownText.build(Self.sections(renaming: "Renamed"), path: "/tmp/reader.md"))

        #expect(abs(top(of: view) - before) < 1)
    }

    @Test func aDocumentReadFromTheTopStaysAtTheTop() {
        let view = view(Self.sections())

        view.show(MarkdownText.build(Self.sections(above: "# Added\n\n"), path: "/tmp/reader.md"))

        #expect(top(of: view) == 0)
        #expect(view.topHeading == "added")
    }

    @Test func aFenceInAKnownLanguageIsColouredAndAnUnknownOneStaysPlain() async {
        let view = view("```swift\nlet a = 1\n```\n\n```mermaid\nlet b = 2\n```\n")
        let text = view.textView.string as NSString

        await view.coloursSettled()

        #expect(colour(at: text.range(of: "let a").location, in: view) == EditorPalette.color(for: .keyword))
        #expect(colour(at: text.range(of: "let b").location, in: view) == nil)
    }

    @Test func aClickOnALinkReportsIt() throws {
        let view = view("[GitHub](https://github.com)")
        let url = try #require(URL(string: "https://github.com"))
        var clicked: [URL] = []
        view.onLink = { clicked.append($0) }

        #expect(view.textView(view.textView, clickedOnLink: url, at: 0))
        #expect(clicked == [url])
    }

    /// A marker at the start of the indent stood apart from its text, like a column of its own.
    @Test func aMarkerEndsJustBeforeItsTextAndANestedOneRightOfItsParentText() throws {
        let view = view("- Bullet\n  - Nested\n\n10. Tenth\n\n- [ ] Task")

        for (marker, words) in [("•", "Bullet"), ("◦", "Nested"), ("10.", "Tenth"), ("☐", "Task")] {
            let gap = try Double(rect(of: words, in: view).minX - rect(of: marker, in: view).maxX)
            #expect(abs(gap - MarkdownStyle.markerGap) < 0.5, "\(marker) ends \(gap) before its text")
        }
        #expect(try rect(of: "◦", in: view).minX > rect(of: "Bullet", in: view).minX)
    }

    /// A background colour fills the whole line, so the inline code of wrapped lines joined into one band.
    @Test func inlineCodeIsTintedOnlyAsHighAsItsText() throws {
        let view = view("Some `code` here.")
        let font = try #require(view.textView.textStorage?.attribute(.font, at: glyphs(of: "code", in: view).location, effectiveRange: nil) as? NSFont)
        let bitmap = try backgrounds(of: view)
        let column = try Int(rect(of: "code", in: view).midX)

        let alphas = (0 ..< bitmap.pixelsHigh).map { bitmap.colorAt(x: column, y: $0)?.alphaComponent ?? 0 }
        let tinted = alphas.filter { $0 > 0 && $0 >= (alphas.max() ?? 0) / 2 }

        #expect(!tinted.isEmpty)
        #expect(Double(tinted.count) <= Double(font.ascender - font.descender) + 2 * MarkdownStyle.inlineCodeOutset.height + 1)
    }

    /// The tint reached into the spaces around the code, so the words beside it looked glued to it.
    @Test func inlineCodeKeepsClearOfTheWordsBesideIt() throws {
        let view = view("Some `code` here.")
        let bitmap = try backgrounds(of: view)
        let row = try Int(baseline(of: "code", in: view)) - 3

        let tinted = (0 ..< bitmap.pixelsWide).filter { (bitmap.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0 }
        let before = try Double(#require(tinted.first)) - Double(rect(of: "Some", in: view).maxX)
        let after = try Double(rect(of: "here", in: view).minX) - Double(#require(tinted.last) + 1)

        #expect(before > 3)
        #expect(after > 3)
    }

    @Test func aSelectionShowsOverInlineCode() throws {
        let view = view("Some `code` here.")
        view.textView.setSelectedRange(NSRange(location: 0, length: (view.textView.string as NSString).length))
        let bitmap = try backgrounds(of: view)
        let row = try Int(baseline(of: "code", in: view)) - 3

        #expect(try bitmap.colorAt(x: Int(rect(of: "code", in: view).midX), y: row) == bitmap.colorAt(x: Int(rect(of: "Some", in: view).midX), y: row))
    }

    private func colour(at index: Int, in view: MarkdownView) -> NSColor? {
        view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil) as? NSColor
    }

    private func glyphs(of words: String, in view: MarkdownView) throws -> NSRange {
        let range = (view.textView.string as NSString).range(of: words)
        try #require(range.location != NSNotFound, "\(words) is not in the text")
        return try #require(view.textView.layoutManager).glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    }

    private func rect(of words: String, in view: MarkdownView) throws -> NSRect {
        let layout = try #require(view.textView.layoutManager)
        return try layout.boundingRect(forGlyphRange: glyphs(of: words, in: view), in: #require(view.textView.textContainer))
    }

    private func baseline(of words: String, in view: MarkdownView) throws -> Double {
        let layout = try #require(view.textView.layoutManager)
        let glyph = try glyphs(of: words, in: view).location
        return Double(layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + layout.location(forGlyphAt: glyph).y)
    }

    /// Only the backgrounds of the first lines, in container points with the top left at the origin, as the text view draws them.
    private func backgrounds(of view: MarkdownView) throws -> NSBitmapImageRep {
        let layout = try #require(view.textView.layoutManager)
        let container = try #require(view.textView.textContainer)
        let width = Int(container.size.width)
        let height = Int(layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).maxY.rounded(.up)) + 2
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0,
        ))
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap)).cgContext
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        layout.drawBackground(forGlyphRange: layout.glyphRange(for: container), at: .zero)
        NSGraphicsContext.current = nil
        return bitmap
    }
}

/// A redraw request per colour made the reader freeze for seconds on a long code fence.
@MainActor
struct MarkdownColourPaintTests {
    private final class CountingTextView: NSTextView {
        var redraws = 0

        override func setNeedsDisplay(_ rect: NSRect, avoidAdditionalLayout flag: Bool) {
            redraws += 1
            super.setNeedsDisplay(rect, avoidAdditionalLayout: flag)
        }
    }

    @Test func aBatchOfColoursAsksForARedrawOfItsRangeNotOnePerColour() {
        let storage = NSTextStorage(string: String(repeating: "let value = compute(1, 2)\n", count: 200))
        let layout = MarkdownLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 600, height: 1e7))
        layout.addTextContainer(container)
        let view = CountingTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), textContainer: container)
        layout.ensureLayout(for: container)
        let words = (0 ..< 200).map { NSRange(location: $0 * 26, length: 3) }
        let colour = { (colour: NSColor) in
            for word in words {
                layout.addTemporaryAttribute(.foregroundColor, value: colour, forCharacterRange: word)
            }
        }

        view.redraws = 0
        colour(.blue)
        let onePerColour = view.redraws
        view.redraws = 0
        layout.paintColours(over: NSRange(location: 0, length: storage.length)) { colour(.red) }

        #expect(onePerColour == words.count)
        #expect(view.redraws > 0 && view.redraws < 5, "redraws \(view.redraws)")
        #expect(layout.temporaryAttribute(.foregroundColor, atCharacterIndex: 26, effectiveRange: nil) as? NSColor == .red)
    }
}
