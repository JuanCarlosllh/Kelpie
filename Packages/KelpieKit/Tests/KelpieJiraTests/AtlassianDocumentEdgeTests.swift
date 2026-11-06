import Foundation
import KelpieEditor
@testable import KelpieJira
import Testing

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

extension AtlassianDocumentTests {
    private func markdown(_ blocks: String) throws -> String {
        try AtlassianDocument.markdown(of: node(#"{"type":"doc","content":[\#(blocks)]}"#), issue: Self.issue, locale: Locale(identifier: "en_US_POSIX"))
    }

    private func expectQuoted(_ markdown: String, sourceLocation: SourceLocation = #_sourceLocation) {
        for line in attackLines(markdown) {
            #expect(line.hasPrefix(">"), "line left the quote: \(line.debugDescription) in \(markdown.debugDescription)", sourceLocation: sourceLocation)
        }
    }

    private func expectIndented(_ markdown: String, sourceLocation: SourceLocation = #_sourceLocation) {
        for line in attackLines(markdown).dropFirst() {
            #expect(line.isEmpty || line.hasPrefix("  "), "line left the item: \(line.debugDescription)", sourceLocation: sourceLocation)
        }
    }

    // Catches: a CR in a link address ends the line that the quote never prefixes, so text after it is live markup outside the quote
    @Test func carriageReturnInALinkAddressStaysInsideTheQuote() throws {
        let link = #"{"type":"text","text":"x","marks":[{"type":"link","attrs":{"href":"https://a.test/\r```\rboom"}}]}"#
        try expectQuoted(markdown(attackQuote(attackParagraph(link))))
        let card = #"{"type":"inlineCard","attrs":{"url":"https://a.test/\r\n---\r\nboom"}}"#
        try expectQuoted(markdown(attackQuote(attackParagraph(card))))
        try expectQuoted(markdown(attackQuote(#"{"type":"blockCard","attrs":{"url":"https://a.test/\r```\rboom"}}"#)))
    }

    // Catches: the real reader draws the text after a CR in a link address as a code fence outside its quote
    @Test func carriageReturnInALinkAddressLeavesNoBlockOutsideTheQuote() throws {
        let link = #"{"type":"text","text":"x","marks":[{"type":"link","attrs":{"href":"https://a.test/\r```\rboom"}}]}"#
        let parsed = try blocks(attackQuote(attackParagraph(link)))
        #expect(parsed.count == 1 && attackListCount(parsed) == 0, "\(parsed)")
        guard case .quote = parsed.first else { Issue.record("not one quote: \(parsed)"); return }
    }

    // Catches: an expand title with CR or CRLF puts its tail outside the quote, where it is a live heading
    @Test func carriageReturnInAnExpandTitleStaysInsideTheQuote() throws {
        for title in [#"a\r# Heading *live*"#, #"a\r\n# Heading *live*"#] {
            let expand = #"{"type":"expand","attrs":{"title":"\#(title)"},"content":[\#(attackParagraph(attackText("body")))]}"#
            try expectQuoted(markdown(attackQuote(expand)))
        }
    }

    // Catches: a code block with CR, CRLF or LF CR in a list item loses its indent on the next line
    @Test func carriageReturnsInAListCodeBlockKeepTheItemIndent() throws {
        let code = #"{"type":"codeBlock","content":[{"type":"text","text":"a\rb\r\nc\n\rd"}]}"#
        try expectIndented(markdown(#"{"type":"bulletList","content":[{"type":"listItem","content":[\#(code)]}]}"#))
    }

    // Catches: a code span in a table cell keeps CR and splits its row
    @Test func carriageReturnsInTableCellCodeSpansKeepTheRowOnOneLine() throws {
        let cell = #"{"type":"tableCell","content":[\#(attackParagraph(#"{"type":"text","text":"a\rb\r\nc","marks":[{"type":"code"}]}"#))]}"#
        let row = #"{"type":"tableRow","content":[\#(cell),\#(cell)]}"#
        let table = try markdown(#"{"type":"table","content":[\#(row),\#(row)]}"#)
        #expect(attackLines(table).count == 3, "\(table.debugDescription)")
    }

    // Catches: a mention, emoji, status, inline attachment or unknown inline node passes CR into a quote unescaped
    @Test func carriageReturnsInOtherInlineNodesStayInsideTheQuote() throws {
        for node in [
            #"{"type":"mention","attrs":{"text":"@a\r# x"}}"#,
            #"{"type":"emoji","attrs":{"text":"a\r# x"}}"#,
            #"{"type":"status","attrs":{"text":"a\r# x"}}"#,
            #"{"type":"mediaInline","attrs":{"alt":"a\r# x"}}"#,
            #"{"type":"unknownInline","text":"a\r# x"}"#,
        ] {
            try expectQuoted(markdown(attackQuote(attackParagraph(node))))
        }
    }

    // Catches: media alt, heading text or a panel with CR leaves its quote
    @Test func carriageReturnsInMediaHeadingAndPanelStayInsideTheQuote() throws {
        try expectQuoted(markdown(attackQuote(#"{"type":"mediaSingle","content":[{"type":"media","attrs":{"alt":"a\r# x"}}]}"#)))
        try expectQuoted(markdown(attackQuote(#"{"type":"heading","attrs":{"level":2},"content":[{"type":"text","text":"a\r# x"}]}"#)))
        try expectQuoted(markdown(#"{"type":"panel","attrs":{"panelType":"info"},"content":[\#(attackParagraph(#"{"type":"text","text":"a\r\n\r\n# x"}"#))]}"#))
    }

    // Catches: a marked run that begins or ends in CR leaks CR into a list item
    @Test func carriageReturnsAtTheEdgesOfMarkedRunsKeepTheItemIndent() throws {
        let run = #"{"type":"text","text":"\r\r**x**\r\n","marks":[{"type":"strong"}]}"#
        let paragraphs = [attackParagraph(attackText("q")), attackParagraph(run), attackParagraph(run)].joined(separator: ",")
        let item = #"{"type":"bulletList","content":[{"type":"listItem","content":[\#(paragraphs)]}]}"#
        try expectIndented(markdown(item))
    }

    // Catches: one malformed mark drops the text it decorates or its good marks
    @Test func aMalformedMarkKeepsTheTextAndItsGoodMarks() throws {
        let text = #"{"type":"text","text":"x","marks":[5,{"type":"strong"},{"nope":1},null]}"#
        #expect(try markdown(attackParagraph(text)) == "**x**")
        #expect(try markdown(attackParagraph(#"{"type":"text","text":"x","marks":"strong"}"#)) == "x")
    }

    // Catches: a non-object element in content drops its siblings, or content of the wrong shape fails the document
    @Test func oddContentElementsAndShapesKeepWhatCanBeRead() throws {
        let inline = #"\#(attackText("a")),7,"s",null,[1],\#(attackText("b"))"#
        #expect(try markdown(attackParagraph(inline)) == "ab")
        #expect(try markdown(#"{"type":"paragraph","content":{"type":"text","text":"x"}}"#) == "")
    }

    // Catches: a malformed grandchild removes the blocks around it in its parent
    @Test func aMalformedNestedChildKeepsItsCousins() throws {
        let good = attackParagraph(attackText("kept"))
        let broken = #"{"type":"listItem","content":[{"text":"no type"},\#(good)]}"#
        let list = #"{"type":"bulletList","content":[\#(broken),{"nope":true},{"type":"listItem","content":[\#(good)]}]}"#
        #expect(try markdown(list) == "- kept\n- kept")
    }
}

private func attackQuote(_ inner: String) -> String {
    #"{"type":"blockquote","content":[\#(inner)]}"#
}

private func attackLines(_ text: String) -> [String] {
    var lines = [""]
    var previous: Unicode.Scalar?
    for scalar in text.unicodeScalars {
        if scalar == "\r" {
            lines.append("")
        } else if scalar == "\n" {
            if previous != "\r" { lines.append("") }
        } else {
            lines[lines.count - 1].unicodeScalars.append(scalar)
        }
        previous = scalar
    }
    return lines
}
