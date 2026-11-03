@testable import KelpieEditor
import Testing

struct CommentHTMLTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let html: String
        let tokens: [CommentHTML.Token]

        var testDescription: String {
            html
        }
    }

    /// Bots fold long sections into details, and Foundation hands each HTML block to Kelpie as one raw run.
    @Test(arguments: [
        Case(html: "<details>\n<summary>Changes (7 files)</summary>\n", tokens: [.detailsOpen(summary: "Changes (7 files)", isOpen: false)]),
        Case(html: "</details>\n<details>\n<summary>X</summary>\n", tokens: [.detailsClose, .detailsOpen(summary: "X", isOpen: false)]),
        Case(html: "</details>\n", tokens: [.detailsClose]),
        Case(html: "<details open>\n<summary>Shown</summary>", tokens: [.detailsOpen(summary: "Shown", isOpen: true)]),
        Case(html: #"<details class="x" open="">"#, tokens: [.detailsOpen(summary: "Details", isOpen: true)]),
        Case(html: "<details><summary><b>Bold</b>  part\n two</summary>", tokens: [.detailsOpen(summary: "Bold part two", isOpen: false)]),
        Case(html: "<DETAILS>\n\n<SUMMARY>Loud</SUMMARY>", tokens: [.detailsOpen(summary: "Loud", isOpen: false)]),
        Case(html: "<details>\n<summary></summary>", tokens: [.detailsOpen(summary: "Details", isOpen: false)]),
    ])
    func detailsFoldTheirBlocks(_ example: Case) {
        #expect(CommentHTML.tokens(in: example.html) == example.tokens)
    }

    /// Tags and comments must never show as text, while the words inside them stay.
    @Test(arguments: [
        Case(html: "<!-- hidden comment -->\n", tokens: []),
        Case(html: "<!-- a --> kept <!-- b", tokens: [.text("kept")]),
        Case(html: "<sub>small</sub><br>after", tokens: [.text("small"), .lineBreak, .text("after")]),
        Case(html: "<br/><br />", tokens: [.lineBreak, .lineBreak]),
        Case(html: #"<img src="https://x/y.png" alt="logo" width=20>"#, tokens: []),
        Case(html: "<p>a</p><p>b</p>", tokens: [.text("a"), .lineBreak, .text("b"), .lineBreak]),
        Case(html: "<b>x</b> <i>y</i>", tokens: [.text("x y")]),
        Case(html: #"<a href="https://e.com" title="a>b">site</a>"#, tokens: [.text("site")]),
        Case(html: "Tom &amp; Jerry &lt;3 &#x1F44B; &#65; &nbsp;&bogus;", tokens: [.text("Tom & Jerry <3 👋 A &bogus;")]),
        Case(html: "a < b", tokens: [.text("a < b")]),
        Case(html: "<summary>Stray</summary>", tokens: [.text("Stray")]),
        Case(html: "<!DOCTYPE html><div", tokens: [.text("<div")]),
    ])
    func otherTagsKeepOnlyTheirText(_ example: Case) {
        #expect(CommentHTML.tokens(in: example.html) == example.tokens)
    }
}
