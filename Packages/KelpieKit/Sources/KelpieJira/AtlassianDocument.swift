import Foundation

/// Jira's Atlassian Document Format as markdown that `CommentMarkdown` draws. Issue text is escaped, so it never becomes markup.
public enum AtlassianDocument {
    static let depthLimit = 32

    /// `issue` is the issue's web page, where attachments that Kelpie never loads can be seen.
    public static func markdown(of node: AtlassianNode, issue: URL?, locale: Locale = .autoupdatingCurrent) -> String {
        Renderer(issue: issue, locale: locale).blocks(node.content, depth: 0).joined(separator: "\n\n")
    }
}

public struct AtlassianNode: Decodable, Sendable, Equatable {
    public let type: String
    let text: String?
    let attrs: AtlassianAttributes
    let marks: [AtlassianMark]
    let content: [AtlassianNode]

    enum CodingKeys: String, CodingKey { case type, text, attrs, marks, content }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        text = try? container.decodeIfPresent(String.self, forKey: .text)
        attrs = (try? container.decodeIfPresent(AtlassianAttributes.self, forKey: .attrs)) ?? AtlassianAttributes()
        marks = Lenient.values(in: container, forKey: .marks)
        content = Lenient.values(in: container, forKey: .content)
    }
}

struct AtlassianAttributes: Decodable, Equatable {
    var level: Int?
    var order: Int?
    var language: String?
    var panelType: String?
    var title: String?
    var state: String?
    var text: String?
    var shortName: String?
    var url: String?
    var timestamp: String?
    var alt: String?

    init() {}

    enum CodingKeys: String, CodingKey {
        case level, order, language, panelType, title, state, text, shortName, url, timestamp, alt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        level = try? container.decodeIfPresent(Int.self, forKey: .level)
        order = try? container.decodeIfPresent(Int.self, forKey: .order)
        language = try? container.decodeIfPresent(String.self, forKey: .language)
        panelType = try? container.decodeIfPresent(String.self, forKey: .panelType)
        title = try? container.decodeIfPresent(String.self, forKey: .title)
        state = try? container.decodeIfPresent(String.self, forKey: .state)
        text = try? container.decodeIfPresent(String.self, forKey: .text)
        shortName = try? container.decodeIfPresent(String.self, forKey: .shortName)
        url = try? container.decodeIfPresent(String.self, forKey: .url)
        timestamp = (try? container.decodeIfPresent(String.self, forKey: .timestamp))
            ?? (try? container.decodeIfPresent(Int.self, forKey: .timestamp)).flatMap { $0.map(String.init) }
        alt = try? container.decodeIfPresent(String.self, forKey: .alt)
    }
}

struct AtlassianMark: Decodable, Equatable {
    let type: String
    let href: String?

    enum CodingKeys: String, CodingKey { case type, attrs }

    enum LinkKeys: String, CodingKey { case href }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        href = try? container.nestedContainer(keyedBy: LinkKeys.self, forKey: .attrs).decodeIfPresent(String.self, forKey: .href)
    }
}

struct Renderer {
    let issue: URL?
    let locale: Locale

    /// Two lists in a row would join into one, so every other one takes the other marker.
    func blocks(_ nodes: [AtlassianNode], depth: Int) -> [String] {
        var alternate = false
        var result: [String] = []
        for node in nodes {
            let marker = Self.listTypes.contains(node.type) && !alternate
            guard let text = block(node, depth: depth + 1, alternate: marker), !text.isEmpty else { continue }
            result.append(text)
            alternate = marker
        }
        return result
    }

    private static let listTypes: Set = ["bulletList", "orderedList", "taskList", "decisionList"]

    private func block(_ node: AtlassianNode, depth: Int, alternate: Bool = false) -> String? {
        let bullet = alternate ? "- " : "* "
        let period = alternate ? "." : ")"
        guard depth < AtlassianDocument.depthLimit else { return escape(plainText(node)) }
        switch node.type {
        case "paragraph": return paragraph(node.content)
        case "heading":
            let text = paragraph(node.content)
            return text.isEmpty ? nil : String(repeating: "#", count: min(max(node.attrs.level ?? 1, 1), 6)) + " " + text
        case "bulletList", "orderedList", "taskList", "decisionList":
            let start = node.attrs.order ?? 1
            let ordered = node.type == "orderedList"
            return list(node.content, depth: depth) { ordered ? "\(start + $0)\(period) " : bullet }
        case "codeBlock":
            // A lone CR would end a line that indent and quote never prefix.
            let text = plainText(node).replacing("\r\n", with: "\n").replacing("\r", with: "\n")
            return codeBlock(text, language: node.attrs.language)
        case "blockquote": return quote(blocks(node.content, depth: depth))
        case "panel":
            let label = ["info": "Info", "note": "Note", "warning": "Warning", "success": "Success", "error": "Error"][node.attrs.panelType ?? ""]
            return quote((label.map { ["**\($0)**"] } ?? []) + blocks(node.content, depth: depth))
        case "rule": return "---"
        case "expand", "nestedExpand": return details(node, depth: depth)
        default: return leaf(node, depth: depth)
        }
    }

    private func leaf(_ node: AtlassianNode, depth: Int) -> String? {
        switch node.type {
        case "table": return table(node)
        case "mediaSingle", "mediaGroup": return node.content.filter { $0.type == "media" }.map(attachment).joined(separator: " ")
        case "media", "mediaInline": return attachment(node)
        case "blockCard", "embedCard": return node.attrs.url.map { link(text: escape($0), url: $0) }
        default:
            if node.content.contains(where: { Self.inlineTypes.contains($0.type) }) { return paragraph(node.content) }
            return blocks(node.content, depth: depth).joined(separator: "\n\n")
        }
    }

    private func details(_ node: AtlassianNode, depth: Int) -> String {
        // Any line break in the title would end the HTML block and turn the rest of it into markdown.
        let title = node.attrs.title.map { $0.split(whereSeparator: \.isNewline).joined(separator: " ") }
        let summary = Self.html(title.flatMap { $0.isEmpty ? nil : $0 } ?? "Details")
        return (["<details><summary>\(summary)</summary>"] + blocks(node.content, depth: depth) + ["</details>"]).joined(separator: "\n\n")
    }

    static let inlineTypes: Set = ["text", "hardBreak", "mention", "emoji", "date", "status", "inlineCard", "mediaInline"]

    private func list(_ items: [AtlassianNode], depth: Int, marker: (Int) -> String) -> String? {
        let lines = items.enumerated().map { index, item -> String in
            var prefix = marker(index)
            let body: String
            if item.type == "taskItem" || item.type == "decisionItem" {
                if item.type == "taskItem" { prefix += item.attrs.state == "DONE" ? "[x] " : "[ ] " }
                let inline = paragraph(item.content.filter { Self.inlineTypes.contains($0.type) })
                let nested = item.content.filter { !Self.inlineTypes.contains($0.type) }
                // An empty task item still needs text after its box, or the box reads as plain text.
                body = ([inline.isEmpty ? "&nbsp;" : inline] + blocks(nested, depth: depth)).joined(separator: "\n\n")
            } else {
                body = blocks(item.content, depth: depth).joined(separator: "\n\n")
            }
            return indent(body, first: prefix)
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private func indent(_ text: String, first prefix: String) -> String {
        let pad = String(repeating: " ", count: prefix.count)
        return text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { index, line in
            index == 0 ? prefix + line : (line.isEmpty ? "" : pad + line)
        }.joined(separator: "\n")
    }

    private func quote(_ blocks: [String]) -> String? {
        guard !blocks.isEmpty else { return nil }
        return blocks.joined(separator: "\n\n").split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")
    }

    private func codeBlock(_ text: String, language: String?) -> String {
        let fence = String(repeating: "`", count: max(3, Self.longestRun(of: "`", in: text) + 1))
        let info = language.map { String($0.filter { $0.isLetter || $0.isNumber || "+#._-".contains($0) }) } ?? ""
        return "\(fence)\(info)\n\(text)\n\(fence)"
    }

    private func table(_ node: AtlassianNode) -> String? {
        let rows = node.content.filter { $0.type == "tableRow" }.map { row in
            row.content.map { Self.escapingPipes(cellText($0)) }
        }
        let columns = rows.map(\.count).max() ?? 0
        guard columns > 0 else { return nil }
        let line = { (cells: [String]) in "| " + (cells + Array(repeating: "", count: columns - cells.count)).joined(separator: " | ") + " |" }
        return ([line(rows[0]), line(Array(repeating: "---", count: columns))] + rows.dropFirst().map(line)).joined(separator: "\n")
    }

    /// A cell holds one line, so its lists and paragraphs join with commas.
    private func cellText(_ node: AtlassianNode) -> String {
        switch node.type {
        case "paragraph", "heading": inline(node.content, breaks: false)
        case "media", "mediaInline": attachment(node)
        case "mediaSingle", "mediaGroup": node.content.filter { $0.type == "media" }.map(attachment).joined(separator: " ")
        default: node.content.map(cellText).filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }

    /// Text pipes are already escaped; a pipe in a code span would still end the cell.
    private static func escapingPipes(_ cell: String) -> String {
        var result = ""
        var previous: Character?
        for character in cell {
            if character == "|", previous != "\\" { result += "\\" }
            result.append(character)
            previous = character
        }
        return result
    }

    func attachment(_ node: AtlassianNode) -> String {
        let name = node.attrs.alt.flatMap { $0.isEmpty ? nil : $0 }
        let text = escape(name.map { "Attachment: \($0)" } ?? "Attachment")
        return issue.map { link(text: text, url: $0.absoluteString) } ?? text
    }

    func plainText(_ node: AtlassianNode) -> String {
        node.text ?? node.attrs.text ?? node.content.map(plainText).joined()
    }

    static func longestRun(of character: Character, in text: String) -> Int {
        var longest = 0
        var run = 0
        for scalar in text {
            run = scalar == character ? run + 1 : 0
            longest = max(longest, run)
        }
        return longest
    }

    static func html(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;")
    }
}
