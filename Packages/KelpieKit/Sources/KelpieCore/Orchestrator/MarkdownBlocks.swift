import Foundation

/// The blocks of an orchestrator reply. Each block's text keeps its inline markdown, which the view renders.
public enum MarkdownBlock: Equatable, Sendable {
    public struct ListItem: Equatable, Sendable {
        public let depth: Int
        /// "•" for a bullet, "3." for a numbered item.
        public let marker: String
        public let text: String
        /// Whether a checklist item, written `[x]` or `[ ]` after its marker, is done. Nil for any other item.
        public let checked: Bool?

        public init(depth: Int, marker: String, text: String, checked: Bool? = nil) {
            self.depth = depth
            self.marker = marker
            self.text = text
            self.checked = checked
        }
    }

    case paragraph(String)
    case heading(Int, String)
    case list([ListItem])
    case code(language: String?, String)
    case quote(String)
    /// A GitHub alert: a quote whose first line is `[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]` or `[!CAUTION]`.
    case callout(CalloutKind, String)
    case table(header: [String], rows: [[String]])
    case rule
}

public enum CalloutKind: String, CaseIterable, Sendable {
    case note, tip, important, warning, caution
}

/// Only what Claude Code's replies use. Anything else stays a paragraph.
public enum MarkdownBlocks {
    public static func parse(_ text: String) -> [MarkdownBlock] {
        var reader = BlockReader(lines: text.components(separatedBy: .newlines))
        return reader.read()
    }

    /// A message the user typed: fenced code becomes code, and the text around it stays one paragraph each, line breaks and all.
    public static func message(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var prose: [String] = []
        var code: [String]?
        var language: String?
        func flushProse() {
            let joined = prose.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !joined.isEmpty { blocks.append(.paragraph(joined)) }
            prose = []
        }
        for line in text.components(separatedBy: .newlines) {
            let isFence = line.trimmingCharacters(in: .whitespaces).hasPrefix("```")
            if let lines = code {
                if isFence {
                    blocks.append(.code(language: language, lines.joined(separator: "\n")))
                    code = nil
                } else {
                    code = lines + [line]
                }
            } else if isFence {
                flushProse()
                let info = line.trimmingCharacters(in: .whitespaces).dropFirst(3).trimmingCharacters(in: .whitespaces)
                language = info.isEmpty ? nil : info
                code = []
            } else {
                prose.append(line)
            }
        }
        if let lines = code { blocks.append(.code(language: language, lines.joined(separator: "\n"))) }
        flushProse()
        return blocks
    }
}

private struct BlockReader {
    let lines: [String]
    private var index = 0
    private var blocks: [MarkdownBlock] = []
    private var paragraph: [String] = []

    init(lines: [String]) {
        self.lines = lines
    }

    mutating func read() -> [MarkdownBlock] {
        while index < lines.count {
            if let block = readBlock() {
                flushParagraph()
                blocks.append(block)
                continue
            }
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { flushParagraph() } else { paragraph.append(trimmed) }
            index += 1
        }
        flushParagraph()
        return blocks
    }

    private mutating func flushParagraph() {
        if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
        paragraph = []
    }

    private mutating func readBlock() -> MarkdownBlock? {
        let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") { return readCode(language: String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)) }
        if let heading = Self.heading(trimmed) {
            index += 1
            return heading
        }
        if trimmed.wholeMatch(of: /(-{3,}|\*{3,}|_{3,})/) != nil {
            index += 1
            return .rule
        }
        if trimmed.hasPrefix(">") { return readQuote() }
        if Self.item(lines[index]) != nil { return readList() }
        if trimmed.hasPrefix("|"), index + 1 < lines.count, Self.isTableSeparator(lines[index + 1]) { return readTable() }
        return nil
    }

    private static func heading(_ line: String) -> MarkdownBlock? {
        guard let match = line.wholeMatch(of: /(#{1,6})\s+(.+)/) else { return nil }
        return .heading(match.1.count, String(match.2).trimmingCharacters(in: .whitespaces))
    }

    private mutating func readCode(language: String) -> MarkdownBlock {
        index += 1
        var code: [String] = []
        while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            code.append(lines[index])
            index += 1
        }
        index += 1
        return .code(language: language.isEmpty ? nil : language, code.joined(separator: "\n"))
    }

    private mutating func readQuote() -> MarkdownBlock {
        var quote: [String] = []
        while index < lines.count, let match = lines[index].trimmingCharacters(in: .whitespaces).wholeMatch(of: />\s?(.*)/) {
            quote.append(String(match.1))
            index += 1
        }
        if let first = quote.first, let match = first.wholeMatch(of: /\[!([A-Za-z]+)\]\s*/), let kind = CalloutKind(rawValue: match.1.lowercased()) {
            return .callout(kind, quote.dropFirst().joined(separator: "\n"))
        }
        return .quote(quote.joined(separator: "\n"))
    }

    private mutating func readList() -> MarkdownBlock {
        var items: [MarkdownBlock.ListItem] = []
        var indents: [Int] = []
        while index < lines.count {
            let line = lines[index]
            if let (indent, item) = Self.item(line) {
                while let last = indents.last, last > indent { indents.removeLast() }
                if indents.last != indent { indents.append(indent) }
                items.append(.init(depth: indents.count - 1, marker: item.marker, text: item.text, checked: item.checked))
            } else if line.first == " " || line.first == "\t", let last = items.popLast(), !line.trimmingCharacters(in: .whitespaces).isEmpty {
                let text = last.text + "\n" + line.trimmingCharacters(in: .whitespaces)
                items.append(.init(depth: last.depth, marker: last.marker, text: text, checked: last.checked))
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty || !continuesAfterBlank() {
                break
            }
            index += 1
        }
        return .list(items)
    }

    private func continuesAfterBlank() -> Bool {
        let next = lines[(index + 1)...].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return next.flatMap(Self.item) != nil
    }

    /// The item at depth zero; `readList` works out its depth from the indents before it.
    private static func item(_ line: String) -> (indent: Int, item: MarkdownBlock.ListItem)? {
        guard let match = line.wholeMatch(of: /(\s*)([-*+]|\d{1,3}[.)])\s+(.*)/) else { return nil }
        let marker = match.2.first?.isNumber == true ? match.2.dropLast() + "." : "•"
        let text = String(match.3).trimmingCharacters(in: .whitespaces)
        guard let box = text.prefixMatch(of: /\[([ xX])\]\s+/) else { return (match.1.count, .init(depth: 0, marker: String(marker), text: text)) }
        return (match.1.count, .init(depth: 0, marker: String(marker), text: String(text[box.range.upperBound...]), checked: box.1 != " "))
    }

    private mutating func readTable() -> MarkdownBlock {
        let header = Self.cells(lines[index])
        index += 2
        var rows: [[String]] = []
        while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
            rows.append(Self.cells(lines[index]))
            index += 1
        }
        return .table(header: header, rows: rows)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).wholeMatch(of: /\|?(\s*:?-{3,}:?\s*\|)+(\s*:?-{3,}:?\s*)?/) != nil
    }

    private static func cells(_ line: String) -> [String] {
        var row = line.trimmingCharacters(in: .whitespaces)
        if row.hasPrefix("|") { row.removeFirst() }
        if row.hasSuffix("|") { row.removeLast() }
        return row.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
