@testable import KelpieCore
import Testing

struct MarkdownBlocksTests {
    @Test func paragraphsSplitOnBlankLinesAndKeepTheirLineBreaks() {
        #expect(MarkdownBlocks.parse("One\nstill one\n\nTwo") == [.paragraph("One\nstill one"), .paragraph("Two")])
    }

    @Test func listsKeepTheirMarkersAndDepth() {
        let text = """
        Workers:
        - **test/readme** waits on you.
        - test/hello-script finished
          and committed.
            - a nested note
        1. First
        2) Second
        """

        #expect(MarkdownBlocks.parse(text) == [
            .paragraph("Workers:"),
            .list([
                .init(depth: 0, marker: "•", text: "**test/readme** waits on you."),
                .init(depth: 0, marker: "•", text: "test/hello-script finished\nand committed."),
                .init(depth: 1, marker: "•", text: "a nested note"),
                .init(depth: 0, marker: "1.", text: "First"),
                .init(depth: 0, marker: "2.", text: "Second"),
            ]),
        ])
    }

    @Test func aCodeFenceKeepsItsLinesUntouched() {
        let text = "Run:\n```bash\nkelpie worker list\n  - not a list\n```\nDone."

        #expect(MarkdownBlocks.parse(text) == [
            .paragraph("Run:"), .code(language: "bash", "kelpie worker list\n  - not a list"), .paragraph("Done."),
        ])
    }

    @Test func anUnclosedFenceRunsToTheEnd() {
        #expect(MarkdownBlocks.parse("```\nhalf") == [.code(language: nil, "half")])
    }

    @Test func headingsQuotesAndRules() {
        let text = "## Status\n> waiting on\n> the user\n\n---\nAfter"

        #expect(MarkdownBlocks.parse(text) == [.heading(2, "Status"), .quote("waiting on\nthe user"), .rule, .paragraph("After")])
    }

    @Test func aTableNeedsItsSeparatorRow() {
        let text = """
        | Worker | State |
        |---|:---:|
        | test/readme | waiting |
        | test/gitignore | done |

        | not a table |
        """

        #expect(MarkdownBlocks.parse(text) == [
            .table(header: ["Worker", "State"], rows: [["test/readme", "waiting"], ["test/gitignore", "done"]]),
            .paragraph("| not a table |"),
        ])
    }
}
