import AppKit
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

        #expect(width(of: view) == MarkdownStyle.column)
        #expect(Double(view.textView.textContainerOrigin.x) == (Double(view.contentSize.width) - MarkdownStyle.column) / 2)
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

        #expect(width(of: view) == MarkdownStyle.column)
        #expect(Double(view.textView.textContainerOrigin.x) == (Double(view.contentSize.width) - MarkdownStyle.column) / 2)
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

    private func colour(at index: Int, in view: MarkdownView) -> NSColor? {
        view.textView.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil) as? NSColor
    }
}
