import Foundation
import KelpieEditor
@testable import KelpieJira
import Testing

struct AtlassianDocumentTests {
    static let issue = URL(string: "https://acme.atlassian.net/browse/ACME-12")

    func node(_ json: String) throws -> AtlassianNode {
        try JSONDecoder().decode(AtlassianNode.self, from: Data(json.utf8))
    }

    func blocks(_ content: String) throws -> [MarkdownBlock] {
        let markdown = try AtlassianDocument.markdown(of: node(#"{"type":"doc","content":[\#(content)]}"#), issue: Self.issue)
        return CommentMarkdown.blocks(of: markdown, base: URL(string: "https://acme.atlassian.net/"))
    }

    func text(_ string: AttributedString) -> String {
        String(string.characters)
    }

    func paragraph(_ text: String, marks: String = "[]") -> String {
        #"{"type":"paragraph","content":[{"type":"text","text":\#(text),"marks":\#(marks)}]}"#
    }

    @Test("a recorded description keeps its headings, lists and attachment links")
    func recordedDescription() throws {
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/jira-adf.json")
        let document = try JSONDecoder().decode(AtlassianNode.self, from: Data(contentsOf: fixture))
        let parsed = CommentMarkdown.blocks(of: AtlassianDocument.markdown(of: document, issue: Self.issue), base: nil)
        let headings = parsed.compactMap { if case let .heading(level, text) = $0 { (level, self.text(text)) } else { nil } }
        #expect(headings.count == 8)
        #expect(headings.first?.0 == 3 && headings.first?.1 == "🖥️ hotel")
        #expect(headings.last?.0 == 2)
        let ordered = parsed.compactMap { if case let .list(true, start, items) = $0 { (start, items.count) } else { nil } }
        #expect(ordered.first?.0 == 1 && ordered.first?.1 == 5)
        let links = CommentMarkdown.links(in: AtlassianDocument.markdown(of: document, issue: Self.issue), base: nil)
        #expect(links.count == 2 && links.allSatisfy { $0 == Self.issue })
    }

    @Test("markdown and HTML characters in issue text stay literal")
    func escapesText() throws {
        let raw = #"*a* _b_ [x](https://evil.example) <details> # `c` | 1. &amp; \"#
        let encoded = try #require(String(data: JSONEncoder().encode(raw), encoding: .utf8))
        let parsed = try blocks(paragraph(encoded))
        guard case let .paragraph(only)? = parsed.first, parsed.count == 1 else { Issue.record("not one paragraph: \(parsed)"); return }
        #expect(text(only) == raw)
        #expect(only.runs.allSatisfy { $0.link == nil && $0.inlinePresentationIntent == nil })
    }

    @Test("marks become emphasis, code and links even with spaces at their edges")
    func marks() throws {
        let parsed = try blocks(#"""
        {"type":"paragraph","content":[
          {"type":"text","text":"Note: ","marks":[{"type":"strong"}]},
          {"type":"text","text":"run "},
          {"type":"text","text":"a`b","marks":[{"type":"code"}]},
          {"type":"text","text":" docs","marks":[{"type":"link","attrs":{"href":"https://example.com/a b"}}]}
        ]}
        """#)
        guard case let .paragraph(line)? = parsed.first else { Issue.record("no paragraph"); return }
        #expect(text(line) == "Note: run a`b docs")
        #expect(line.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true && text(AttributedString(line[$0.range])) == "Note:" })
        #expect(line.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true && text(AttributedString(line[$0.range])) == "a`b" })
        #expect(line.runs.compactMap(\.link).map(\.absoluteString) == ["https://example.com/a%20b"])
    }

    @Test("nested lists, task boxes, code blocks and quotes keep their structure")
    func structure() throws {
        let parsed = try blocks(#"""
        {"type":"bulletList","content":[{"type":"listItem","content":[\#(paragraph("\"outer\"")),
          {"type":"orderedList","attrs":{"order":3},"content":[{"type":"listItem","content":[\#(paragraph("\"inner\""))]}]}]}]},
        {"type":"taskList","content":[{"type":"taskItem","attrs":{"state":"DONE"},"content":[{"type":"text","text":"shipped"}]},
          {"type":"taskItem","attrs":{"state":"TODO"},"content":[{"type":"text","text":"tested"}]}]},
        {"type":"codeBlock","attrs":{"language":"swift"},"content":[{"type":"text","text":"let a = \"```\""}]},
        {"type":"panel","attrs":{"panelType":"warning"},"content":[\#(paragraph("\"careful\""))]}
        """#)
        guard parsed.count == 4 else { Issue.record("blocks: \(parsed)"); return }
        guard case let .list(false, _, outer) = parsed[0], case let .list(true, 3, inner)? = outer.first?.blocks.last else {
            Issue.record("no nested list: \(parsed[0])")
            return
        }
        #expect(inner.count == 1)
        guard case let .list(_, _, tasks) = parsed[1] else { Issue.record("no task list"); return }
        #expect(tasks.map(\.task) == [true, false])
        #expect(parsed[2] == .code(language: "swift", text: "let a = \"```\""))
        guard case let .quote(panel) = parsed[3], case let .paragraph(label)? = panel.first else { Issue.record("no panel"); return }
        #expect(text(label) == "Warning")
    }

    @Test("an expand folds under its title, and a title cannot add markup")
    func expand() throws {
        let parsed = try blocks(#"{"type":"expand","attrs":{"title":"Logs </summary><b>x"},"content":[\#(paragraph("\"hidden\""))]}"#)
        guard case let .details(summary, isOpen, inner)? = parsed.first else { Issue.record("no details: \(parsed)"); return }
        #expect(summary == "Logs </summary><b>x")
        #expect(!isOpen && inner.count == 1)
    }

    @Test("a table keeps its header and cells, and a pipe in a cell stays in its cell")
    func table() throws {
        let cell = { (kind: String, text: String) in #"{"type":"\#(kind)","content":[\#(paragraph("\"" + text + "\""))]}"# }
        let parsed = try blocks(#"""
        {"type":"table","content":[
          {"type":"tableRow","content":[\#(cell("tableHeader", "Name")),\#(cell("tableHeader", "Value"))]},
          {"type":"tableRow","content":[\#(cell("tableCell", "a|b")),\#(cell("tableCell", "2"))]}]}
        """#)
        guard case let .table(_, header, rows)? = parsed.first else { Issue.record("no table: \(parsed)"); return }
        #expect(header.map(text) == ["Name", "Value"])
        #expect(rows.map { $0.map(text) } == [["a|b", "2"]])
    }

    @Test("mentions, smart links and dates read as Jira shows them")
    func inlineNodes() throws {
        let markdown = try AtlassianDocument.markdown(of: node(#"""
        {"type":"doc","content":[{"type":"paragraph","content":[
          {"type":"mention","attrs":{"id":"x","text":"@Ana *B*"}},{"type":"text","text":" see "},
          {"type":"inlineCard","attrs":{"url":"https://acme.atlassian.net/browse/ACME-9"}},{"type":"text","text":" by "},
          {"type":"date","attrs":{"timestamp":"1767225600000"}},{"type":"hardBreak"}]}]}
        """#), issue: nil, locale: Locale(identifier: "en_US_POSIX"))
        guard case let .paragraph(line)? = CommentMarkdown.blocks(of: markdown, base: nil).first else { Issue.record("\(markdown)"); return }
        #expect(text(line) == "@Ana *B* see ACME-9 by Jan 1, 2026")
        #expect(line.runs.compactMap(\.link).map(\.absoluteString) == ["https://acme.atlassian.net/browse/ACME-9"])
    }
}
