import Foundation

public indirect enum MarkdownBlock: Equatable, Sendable {
    case paragraph(AttributedString)
    case heading(Int, AttributedString)
    case list(ordered: Bool, start: Int, items: [MarkdownItem])
    case quote([MarkdownBlock])
    case code(language: String?, text: String)
    case table(alignments: [PresentationIntent.TableColumn.Alignment], header: [AttributedString], rows: [[AttributedString]])
    case rule
    case details(summary: String, isOpen: Bool, blocks: [MarkdownBlock])
}

public struct MarkdownItem: Equatable, Sendable {
    /// Nil for a plain item, else whether its box is ticked.
    public let task: Bool?
    public let blocks: [MarkdownBlock]
}

/// Which links a parse keeps. A comment opens only web links and shows an image as a link; the reader also follows files and draws images.
public struct MarkdownLinks: Sendable {
    let schemes: Set<String>
    let keepsImages: Bool

    public static let comment = MarkdownLinks(schemes: ["http", "https"], keepsImages: false)
    public static let reader = MarkdownLinks(schemes: ["http", "https", "file"], keepsImages: true)
}

/// A comment's markdown as blocks to draw. Foundation parses it, and Kelpie adds what GitHub draws beyond CommonMark:
/// details, task boxes and emoji shortcodes. Inline text keeps only its style, a link and, for the reader, an image.
public enum CommentMarkdown {
    static let depthLimit = 32

    private static let options = AttributedString.MarkdownParsingOptions(
        allowsExtendedAttributes: true,
        interpretedSyntax: .full,
        failurePolicy: .returnPartiallyParsedIfPossible,
    )

    public static func blocks(of markdown: String, emoji: [String: String] = [:], base: URL?, links: MarkdownLinks = .comment) -> [MarkdownBlock] {
        guard let parsed = try? AttributedString(markdown: markdown, options: options, baseURL: base) else {
            return [.paragraph(AttributedString(markdown))]
        }
        let leaves = parsed.runs.map { Leaf(run: $0, in: parsed, emoji: emoji, links: links) }
        return blocks(leaves[...], depth: 0)
    }

    public static func links(in markdown: String, base: URL?) -> [URL] {
        links(in: blocks(of: markdown, base: base))
    }

    private static func links(in blocks: [MarkdownBlock]) -> [URL] {
        blocks.flatMap { block -> [URL] in
            switch block {
            case let .paragraph(text), let .heading(_, text): text.runs.compactMap(\.link)
            case let .list(_, _, items): items.flatMap { links(in: $0.blocks) }
            case let .quote(inner), let .details(_, _, inner): links(in: inner)
            case let .table(_, header, rows): (header + rows.joined()).flatMap { $0.runs.compactMap(\.link) }
            case .code, .rule: []
            }
        }
    }

    /// Groups the leaves under the same block at `depth`. HTML that sits right in this container opens and closes details.
    private static func blocks(_ leaves: ArraySlice<Leaf>, depth: Int) -> [MarkdownBlock] {
        guard depth < depthLimit else { return [.paragraph(text(of: leaves))] }
        var container = DetailsStack()
        var index = leaves.startIndex
        while index < leaves.endIndex {
            let leaf = leaves[index]
            guard leaf.path.count > depth else {
                container.read(leaf)
                index += 1
                continue
            }
            let identity = leaf.path[depth].identity
            let end = leaves[index...].firstIndex { $0.path.count <= depth || $0.path[depth].identity != identity } ?? leaves.endIndex
            container.append(blocks(of: leaf.path[depth].kind, leaves[index ..< end], depth: depth))
            index = end
        }
        return container.finish()
    }

    private static func blocks(of kind: PresentationIntent.Kind, _ leaves: ArraySlice<Leaf>, depth: Int) -> [MarkdownBlock] {
        switch kind {
        case .paragraph:
            [.paragraph(text(of: leaves))]
        case let .header(level):
            [.heading(level, text(of: leaves))]
        case let .codeBlock(language):
            [.code(language: language.flatMap { $0.isEmpty ? nil : $0 }, text: String(text(of: leaves).characters).trimmingSuffix("\n"))]
        case .thematicBreak:
            [.rule]
        case .blockQuote:
            [.quote(blocks(leaves, depth: depth + 1))]
        case .orderedList, .unorderedList:
            [list(ordered: kind == .orderedList, leaves, depth: depth)]
        case let .table(columns):
            [table(columns: columns, leaves, depth: depth)]
        default:
            blocks(leaves, depth: depth + 1)
        }
    }

    private static func list(ordered: Bool, _ leaves: ArraySlice<Leaf>, depth: Int) -> MarkdownBlock {
        let items = groups(leaves, depth: depth + 1)
        let start = items.first.flatMap { leaves[$0].first?.path[depth + 1].kind.ordinal } ?? 1
        return .list(ordered: ordered, start: start, items: items.map { item(blocks(leaves[$0], depth: depth + 2)) })
    }

    /// GitHub ticks a box written as `[ ]` or `[x]` at the start of an item.
    private static func item(_ blocks: [MarkdownBlock]) -> MarkdownItem {
        guard case let .paragraph(text) = blocks.first else { return MarkdownItem(task: nil, blocks: blocks) }
        let prefix = String(text.characters.prefix(4))
        guard let ticked = ["[ ] ": false, "[x] ": true, "[X] ": true][prefix] else { return MarkdownItem(task: nil, blocks: blocks) }
        let rest = AttributedString(text[text.index(text.startIndex, offsetByCharacters: 4)...])
        return MarkdownItem(task: ticked, blocks: [.paragraph(rest)] + blocks.dropFirst())
    }

    private static func table(columns: [PresentationIntent.TableColumn], _ leaves: ArraySlice<Leaf>, depth: Int) -> MarkdownBlock {
        var header = Array(repeating: AttributedString(), count: columns.count)
        var rows: [[AttributedString]] = []
        for row in groups(leaves, depth: depth + 1) {
            var cells = Array(repeating: AttributedString(), count: columns.count)
            for cell in groups(leaves[row], depth: depth + 2) {
                guard case let .tableCell(column) = leaves[cell].first?.path[depth + 2].kind, cells.indices.contains(column) else { continue }
                cells[column] = text(of: leaves[cell])
            }
            if leaves[row].first?.path[depth + 1].kind == .tableHeaderRow { header = cells } else { rows.append(cells) }
        }
        return .table(alignments: columns.map(\.alignment), header: header, rows: rows)
    }

    /// The ranges of leaves that share their block at `depth`.
    private static func groups(_ leaves: ArraySlice<Leaf>, depth: Int) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var index = leaves.startIndex
        while index < leaves.endIndex {
            guard leaves[index].path.count > depth else {
                index += 1
                continue
            }
            let identity = leaves[index].path[depth].identity
            let end = leaves[index...].firstIndex { $0.path.count <= depth || $0.path[depth].identity != identity } ?? leaves.endIndex
            ranges.append(index ..< end)
            index = end
        }
        return ranges
    }

    private static func text(of leaves: ArraySlice<Leaf>) -> AttributedString {
        leaves.reduce(into: AttributedString()) { $0 += $1.text }
    }
}

/// One run of the parsed comment: where it sits, outermost block first, and its text, or the HTML of a block.
private struct Leaf {
    let path: [PresentationIntent.IntentType]
    let text: AttributedString
    let html: String?

    init(run: AttributedString.Runs.Run, in parsed: AttributedString, emoji: [String: String], links: MarkdownLinks) {
        path = (run.presentationIntent?.components ?? []).reversed()
        let raw = String(parsed[run.range].characters)
        let style = run.inlinePresentationIntent ?? []
        if style.contains(.blockHTML) {
            html = Self.replacingShortcodes(in: raw, emoji: emoji)
            text = AttributedString()
            return
        }
        html = nil
        if style.contains(.inlineHTML) {
            text = AttributedString(CommentHTML.tokens(in: Self.replacingShortcodes(in: raw, emoji: emoji)).map(\.inlineText).joined())
            return
        }
        var attributes = AttributeContainer()
        attributes.inlinePresentationIntent = run.inlinePresentationIntent
        let target = links.keepsImages ? run.link : run.imageURL ?? run.link
        attributes.link = target.map(\.absoluteURL).flatMap { url in url.scheme.map { links.schemes.contains($0.lowercased()) } == true ? url : nil }
        if links.keepsImages { attributes.imageURL = run.imageURL.map(\.absoluteURL) }
        let isCode = style.contains(.code) || path.contains { $0.kind.isCodeBlock }
        text = AttributedString(isCode ? raw : Self.replacingShortcodes(in: raw, emoji: emoji), attributes: attributes)
    }

    private static func replacingShortcodes(in text: String, emoji: [String: String]) -> String {
        guard !emoji.isEmpty else { return text }
        return text.replacing(/:([a-z0-9_+\-]+):/) { emoji[String($0.1)] ?? String($0.0) }
    }
}

/// The blocks of one container, with the details that HTML opened and has not closed yet.
private struct DetailsStack {
    private struct Level {
        var summary = ""
        var isOpen = false
        var blocks: [MarkdownBlock] = []
    }

    private var levels = [Level()]

    mutating func append(_ blocks: [MarkdownBlock]) {
        levels[levels.count - 1].blocks += blocks
    }

    /// HTML text between tags reads as a paragraph, and a stray close outside any details is dropped.
    mutating func read(_ leaf: Leaf) {
        guard let html = leaf.html else {
            if !leaf.text.characters.isEmpty { append([.paragraph(leaf.text)]) }
            return
        }
        var words = ""
        func flush() {
            let text = words.trimmingCharacters(in: .newlines)
            if !text.isEmpty { append([.paragraph(AttributedString(text))]) }
            words = ""
        }
        for token in CommentHTML.tokens(in: html) {
            switch token {
            case let .text(text):
                words += text
            case .lineBreak:
                words += "\n"
            case let .detailsOpen(summary, isOpen):
                flush()
                levels.append(Level(summary: summary, isOpen: isOpen))
            case .detailsClose:
                flush()
                close()
            }
        }
        flush()
    }

    mutating func finish() -> [MarkdownBlock] {
        while levels.count > 1 {
            close()
        }
        return levels[0].blocks
    }

    private mutating func close() {
        guard levels.count > 1, let level = levels.popLast() else { return }
        append([.details(summary: level.summary, isOpen: level.isOpen, blocks: level.blocks)])
    }
}

private extension CommentHTML.Token {
    var inlineText: String {
        switch self {
        case let .text(text): text
        case .lineBreak: "\n"
        case let .detailsOpen(summary, _): summary
        case .detailsClose: ""
        }
    }
}

private extension PresentationIntent.Kind {
    var ordinal: Int? {
        if case let .listItem(ordinal) = self { return ordinal }
        return nil
    }

    var isCodeBlock: Bool {
        if case .codeBlock = self { return true }
        return false
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}
