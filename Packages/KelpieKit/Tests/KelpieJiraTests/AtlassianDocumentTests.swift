import Foundation
import KelpieEditor
@testable import KelpieJira
import Testing

struct AtlassianDocumentTests {
    private static let issue = URL(string: "https://acme.atlassian.net/browse/ACME-12")

    private func node(_ json: String) throws -> AtlassianNode {
        try JSONDecoder().decode(AtlassianNode.self, from: Data(json.utf8))
    }

    private func blocks(_ content: String) throws -> [MarkdownBlock] {
        let markdown = try AtlassianDocument.markdown(of: node(#"{"type":"doc","content":[\#(content)]}"#), issue: Self.issue)
        return CommentMarkdown.blocks(of: markdown, base: URL(string: "https://acme.atlassian.net/"))
    }

    private func text(_ string: AttributedString) -> String {
        String(string.characters)
    }

    private func paragraph(_ text: String, marks: String = "[]") -> String {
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

extension AtlassianDocumentTests {
    private func render(_ children: String...) throws -> [MarkdownBlock] {
        try blocks(children.joined(separator: ","))
    }

    @Test("Catches: an empty paragraph between two bullet lists lets them merge into one list")
    func bulletListsAcrossEmptyParagraph() throws {
        let item = { (text: String) in attackNode("listItem", attackParagraph(attackText(text))) }
        let blocks = try render(attackNode("bulletList", item("a")), #"{"type":"paragraph"}"#, attackNode("bulletList", item("b")))
        #expect(attackListCount(blocks) == 2)
    }

    @Test("Catches: an empty paragraph between two ordered lists continues the first numbering")
    func orderedListsAcrossEmptyParagraph() throws {
        let item = { (text: String) in attackNode("listItem", attackParagraph(attackText(text))) }
        let first = attackNode("orderedList", attrs: #"{"order":1}"#, item("a"), item("b"))
        let second = attackNode("orderedList", attrs: #"{"order":1}"#, item("c"))
        let blocks = try render(first, #"{"type":"paragraph"}"#, second)
        #expect(attackListCount(blocks) == 2)
    }

    @Test("Catches: a code mark with a pipe splits a table cell in two")
    func pipeInCodeInsideTableCell() throws {
        let header = attackNode(
            "tableRow",
            attackNode("tableHeader", attackParagraph(attackText("cmd"))),
            attackNode("tableHeader", attackParagraph(attackText("what"))),
        )
        let row = attackNode(
            "tableRow",
            attackNode("tableCell", attackParagraph(attackText("ls | grep x", marks: ["code"]))),
            attackNode("tableCell", attackParagraph(attackText("list"))),
        )
        let blocks = try render(attackNode("table", header, row))
        guard case let .table(_, _, rows)? = blocks.first, let cells = rows.first else { Issue.record("no table"); return }
        #expect(cells.map { String($0.characters) } == ["ls | grep x", "list"])
    }

    @Test("Catches: list items inside a table cell run together into one word")
    func bulletListInsideTableCell() throws {
        let header = attackNode("tableRow", attackNode("tableHeader", attackParagraph(attackText("steps"))))
        let list = attackNode(
            "bulletList",
            attackNode("listItem", attackParagraph(attackText("alpha"))),
            attackNode("listItem", attackParagraph(attackText("beta"))),
        )
        let row = attackNode("tableRow", attackNode("tableCell", list))
        let blocks = try render(attackNode("table", header, row))
        guard case let .table(_, _, rows)? = blocks.first, let cell = rows.first?.first else { Issue.record("no table"); return }
        let shown = String(cell.characters)
        #expect(shown.contains("alpha") && shown.contains("beta"))
        #expect(!shown.contains("alphabeta"))
    }

    @Test("Catches: an attachment inside a table cell vanishes instead of linking to the issue")
    func mediaInsideTableCell() throws {
        let media = attackNode("mediaSingle", attackNode("media", attrs: #"{"id":"a","type":"file","collection":"c"}"#))
        let header = attackNode(
            "tableRow",
            attackNode("tableHeader", attackParagraph(attackText("shot"))),
            attackNode("tableHeader", attackParagraph(attackText("note"))),
        )
        let row = attackNode("tableRow", attackNode("tableCell", media), attackNode("tableCell", attackParagraph(attackText("see image"))))
        let blocks = try render(attackNode("table", header, row))
        guard case let .table(_, _, rows)? = blocks.first, let cell = rows.first?.first else { Issue.record("no table: \(blocks)"); return }
        #expect(cell.runs.compactMap(\.link).map(\.absoluteString) == [Self.issue?.absoluteString ?? ""])
    }

    @Test("Catches: an inline attachment inside a paragraph vanishes instead of linking to the issue")
    func inlineMediaInParagraph() throws {
        let inline = attackNode("mediaInline", attrs: #"{"id":"a","type":"file","collection":"c"}"#)
        let blocks = try render(attackParagraph(attackText("see "), inline))
        guard case let .paragraph(text)? = blocks.first else { Issue.record("no paragraph"); return }
        #expect(text.runs.compactMap(\.link).map(\.absoluteString) == [Self.issue?.absoluteString ?? ""])
    }

    @Test("Catches: a caption under a picture is drawn as a second attachment")
    func captionIsNotAnAttachment() throws {
        let single = attackNode(
            "mediaSingle",
            attackNode("media", attrs: #"{"id":"a","type":"file","collection":"c","alt":"shot.png"}"#),
            attackNode("caption", attackText("a caption")),
        )
        let shown = try attackPlain(render(single))
        #expect(shown.components(separatedBy: "Attachment").count - 1 == 1)
    }

    @Test("Catches: an empty checkbox item loses its box")
    func emptyTaskItemKeepsBox() throws {
        let done = attackNode("taskItem", attrs: #"{"localId":"1","state":"DONE"}"#, attackText("a"))
        let empty = attackNode("taskItem", attrs: #"{"localId":"2","state":"TODO"}"#)
        let blocks = try render(attackNode("taskList", attrs: #"{"localId":"x"}"#, done, empty))
        guard case let .list(_, _, items)? = blocks.first else { Issue.record("no list"); return }
        #expect(items.map(\.task) == [true, false])
    }

    @Test("Catches: an expand inside a list item or a panel stops folding")
    func expandInsideContainers() throws {
        let expand = attackNode("expand", attrs: #"{"title":"More"}"#, attackParagraph(attackText("hidden")))
        let list = attackNode("bulletList", attackNode("listItem", attackParagraph(attackText("x")), expand))
        let panel = attackNode("panel", attrs: #"{"panelType":"info"}"#, expand)
        let blocks = try render(list, panel)
        guard case let .list(_, _, items)? = blocks.first, case let .quote(inner)? = blocks.last else { Issue.record("shape"); return }
        let inList = items.first?.blocks.contains { if case .details = $0 { true } else { false } }
        let inPanel = inner.contains { if case .details = $0 { true } else { false } }
        #expect(inList == true)
        #expect(inPanel)
    }

    @Test("Catches: lists nested past the depth limit drop their text")
    func deepListKeepsText() throws {
        var inner = attackParagraph(attackText("deep"))
        for _ in 0 ..< 40 { inner = attackNode("bulletList", attackNode("listItem", inner)) }
        let shown = try attackPlain(render(inner)).filter { !$0.isWhitespace }
        #expect(shown == "deep")
    }

    @Test("Catches: quotes nested past the depth limit drop their text or show their markers")
    func deepQuoteKeepsText() throws {
        var inner = attackParagraph(attackText("deep"))
        for _ in 0 ..< 40 { inner = attackNode("blockquote", inner) }
        let shown = try attackPlain(render(inner)).filter { !$0.isWhitespace }
        #expect(shown == "deep")
    }

    @Test("Catches: an ASCII character that can start markup is left unescaped in some position")
    func everyAsciiPunctuationStaysLiteral() throws {
        let marks = (33 ... 126).map { Character(UnicodeScalar(UInt8($0))) }.filter { !$0.isLetter && !$0.isNumber }
        for mark in marks {
            for sample in ["\(mark)x", "1\(mark) x", "x\(mark)\(mark)\(mark)", "\(mark)\(mark)\(mark) x", "\(mark) x", "x \(mark)y\(mark) z"] {
                let blocks = try render(attackParagraph(attackText(sample)))
                guard blocks.count == 1, case let .paragraph(text)? = blocks.first else {
                    Issue.record("\(sample) became \(blocks)")
                    continue
                }
                #expect(String(text.characters) == sample)
                #expect(text.runs.allSatisfy { $0.link == nil })
            }
        }
    }

    @Test("Catches: a link address that ends in a backslash breaks the link")
    func backslashEndingLinkAddress() throws {
        let linked = #"{"type":"text","text":"docs","marks":[{"type":"link","attrs":{"href":"https://example.com/dir\\"}}]}"#
        let blocks = try render(attackParagraph(linked))
        guard case let .paragraph(text)? = blocks.first else { Issue.record("no paragraph"); return }
        #expect(String(text.characters) == "docs")
        #expect(text.runs.contains { $0.link != nil })
    }

    @Test("Catches: a newline that ends a plain text node before a bold one is dropped and glues the words")
    func newlineBeforeStyledText() throws {
        let blocks = try render(attackParagraph(attackText("line one\n"), attackText("two", marks: ["strong"])))
        guard case let .paragraph(line)? = blocks.first else { Issue.record("no paragraph"); return }
        #expect(!String(line.characters).contains("onetwo"))
    }
}

private func attackQuoted(_ text: String) -> String {
    let body = text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"").replacing("\n", with: "\\n")
    return "\"\(body)\""
}

private func attackText(_ text: String, marks: [String] = []) -> String {
    let list = marks.map { #"{"type":"\#($0)"}"# }.joined(separator: ",")
    let tail = marks.isEmpty ? "" : #","marks":[\#(list)]"#
    return #"{"type":"text","text":\#(attackQuoted(text))\#(tail)}"#
}

private func attackNode(_ type: String, attrs: String = "{}", _ children: String...) -> String {
    #"{"type":"\#(type)","attrs":\#(attrs),"content":[\#(children.joined(separator: ","))]}"#
}

private func attackParagraph(_ inline: String...) -> String {
    #"{"type":"paragraph","content":[\#(inline.joined(separator: ","))]}"#
}

private func attackPlain(_ blocks: [MarkdownBlock]) -> String {
    blocks.map { block -> String in
        switch block {
        case let .paragraph(text), let .heading(_, text): String(text.characters)
        case let .list(_, _, items): items.map { attackPlain($0.blocks) }.joined(separator: " ")
        case let .quote(inner): attackPlain(inner)
        case let .code(_, text): text
        case let .table(_, header, rows): (header + rows.joined()).map { String($0.characters) }.joined(separator: " | ")
        case .rule: ""
        case let .details(summary, _, inner): summary + " " + attackPlain(inner)
        }
    }.joined(separator: " ")
}

private func attackListCount(_ blocks: [MarkdownBlock]) -> Int {
    blocks.filter { if case .list = $0 { true } else { false } }.count
}

extension AtlassianDocumentTests {
    // Catches: CR or CRLF treated as a line break that indent and quote do not prefix, so text leaves its quote as live markup
    @Test func carriageReturnsStayInsideTheirContainer() throws {
        let text = try #require(String(data: JSONEncoder().encode("first\r# heading\r\n[x](https://evil.example)"), encoding: .utf8))
        let parsed = try blocks(#"{"type":"blockquote","content":[\#(paragraph(text, marks: #"[{"type":"code"}]"#))]}"#)
        guard parsed.count == 1, case let .quote(inner) = parsed[0] else { Issue.record("text left the quote: \(parsed)"); return }
        #expect(inner.allSatisfy { if case .paragraph = $0 { true } else { false } })
        #expect(inner.allSatisfy { block in
            guard case let .paragraph(line) = block else { return false }
            return line.runs.allSatisfy { $0.link == nil }
        })
    }

    // Catches: an all-or-nothing content array decode, where one child without a type empties the whole document
    @Test func oneMalformedChildKeepsItsSiblings() throws {
        let parsed = try blocks(#"\#(paragraph("\"kept\"")),{"content":[]},\#(paragraph("\"also kept\""))"#)
        #expect(parsed.compactMap { if case let .paragraph(line) = $0 { text(line) } else { nil } } == ["kept", "also kept"])
    }
}
