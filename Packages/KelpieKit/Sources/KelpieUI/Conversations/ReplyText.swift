import AppKit
import KelpieCore
import enum KelpieEditor.EditorPalette
import enum KelpieEditor.FenceHighlights

/// Inline markdown, then the spans `ReplyLinks` finds restyled as chips. Code spans keep their text.
/// It records the links it met, so new data for one of them lays out only the texts that hold it.
final class ReplyInline {
    private static let workerScheme = "kelpie-worker"
    /// Text without any of these holds no inline markdown, so it skips the parser.
    private static let markup = CharacterSet(charactersIn: "*_`[]~\\<&")

    let context: ReplyContext
    private(set) var links: Set<ReplyContext.LinkKey> = []

    init(context: ReplyContext) {
        self.context = context
    }

    static func worker(in url: URL) -> TerminalID? {
        guard url.scheme == workerScheme, let number = url.host.flatMap(Int.init) else { return nil }
        return TerminalID(rawValue: number)
    }

    /// Only the first mention of a worker says its status, and `labelled` false, as in a table, says none.
    func attributed(_ text: String, font: NSFont = ReplyStyle.body, colour: NSColor = .labelColor, labelled: Bool = true) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        if text.rangeOfCharacter(from: Self.markup) == nil {
            result.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: colour]))
        } else {
            let parsed = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
            for run in parsed.runs {
                result.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: attributes(of: run, font: font, colour: colour)))
            }
        }
        addChips(to: result, font: font, labelled: labelled)
        result.mutableString.replaceOccurrences(of: "\n", with: "\u{2028}", range: NSRange(location: 0, length: result.length))
        return result
    }

    private func attributes(of run: AttributedString.Runs.Run, font: NSFont, colour: NSColor) -> [NSAttributedString.Key: Any] {
        let intent = run.inlinePresentationIntent ?? []
        var attributes: [NSAttributedString.Key: Any] = [.font: ReplyStyle.font(font, intent), .foregroundColor: colour]
        if intent.contains(.code) { attributes[.replyCode] = true }
        if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if let link = run.link { attributes[.link] = link }
        return attributes
    }

    private func addChips(to text: NSMutableAttributedString, font: NSFont, labelled: Bool) {
        let plain = text.string
        let links = ReplyLinks.scan(plain, names: context.names.map { ($0.text, $0.terminal) })
        guard !links.isEmpty else { return }
        var mentioned: Set<TerminalID> = []
        let firsts = links.map { link in
            guard labelled, case let .worker(terminal) = link.kind else { return false }
            return mentioned.insert(terminal).inserted
        }
        for (link, first) in zip(links, firsts).reversed() {
            let range = NSRange(link.range, in: plain)
            var isCode = false
            text.enumerateAttribute(.replyCode, in: range) { value, _, stop in
                if value != nil {
                    isCode = true
                    stop.pointee = true
                }
            }
            guard !isCode else { continue }
            text.replaceCharacters(in: range, with: chip(link.kind, text: String(plain[link.range]), font: font, labelled: first))
        }
    }

    private func chip(_ kind: ReplyLink.Kind, text: String, font: NSFont, labelled: Bool) -> NSAttributedString {
        switch kind {
        case let .worker(terminal): return worker(terminal, text: text, font: font, labelled: labelled)
        case let .gitHub(url, reference):
            if case let .pullRequest(number) = reference.item { return pullRequest(url, reference, number: number, font: font) }
        case let .jiraIssue(url, key): return jiraIssue(url, key: key, font: font)
        case .confluence, .web: break
        }
        guard let url = kind.url else { return NSAttributedString(string: text) }
        return link(url, title: ReplyLinks.title(of: kind) ?? text, font: font, fill: ReplyStyle.chipFill, symbol: kind.symbol)
    }

    private func worker(_ terminal: TerminalID, text: String, font: NSFont, labelled: Bool) -> NSAttributedString {
        guard let row = context.workers[terminal], let url = URL(string: "\(Self.workerScheme)://\(terminal.rawValue)") else {
            return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        }
        let strong = ReplyStyle.font(font, .stronglyEmphasized)
        let chip = link(url, title: text, font: strong, fill: row.needsYou ? ReplyStyle.attentionChipFill : ReplyStyle.chipFill)
        if !labelled {
            return chip
        } else if row.needsYou {
            chip.append(Self.suffix("needs you", font: strong, colour: ReplyStyle.attention))
        } else if let key = row.jiraKey, let status = row.jiraStatus, text.caseInsensitiveCompare(key) == .orderedSame {
            chip.append(Self.suffix(status, font: strong, colour: .secondaryLabelColor))
        }
        return chip
    }

    /// A link on the site holds its key, so the issue's data lays it out again. With data it reads as key, summary and status.
    private func jiraIssue(_ url: URL, key: JiraIssueKey, font: NSFont) -> NSAttributedString {
        let symbol = ReplyLink.Kind.jiraIssue(url, key).symbol
        guard let site = context.jiraSite, url.host?.lowercased() == site.lowercased() else {
            return link(url, title: key.rawValue, font: font, fill: ReplyStyle.chipFill, symbol: symbol)
        }
        links.insert(.jira(key))
        guard let issue = context.jiraIssues[key] else { return link(url, title: key.rawValue, font: font, fill: ReplyStyle.chipFill, symbol: symbol) }
        let summary = issue.summary.count > Self.summaryLength ? issue.summary.prefix(Self.summaryLength - 1) + "…" : issue.summary
        let chip = link(url, title: "\(key.rawValue) \(summary)", font: font, fill: ReplyStyle.chipFill, symbol: symbol, image: issue.icon)
        chip.addAttribute(.font, value: ReplyStyle.font(font, .stronglyEmphasized), range: NSRange(location: 1, length: (key.rawValue as NSString).length))
        appendLozenge(issue.status, tint: issue.category.statusTint, to: chip)
        return chip
    }

    private static let summaryLength = 40

    /// The status joins the chip's pill but not its link, so it keeps its own colour.
    private func appendLozenge(_ status: String, tint: StatusTint, to chip: NSMutableAttributedString) {
        guard let pill = chip.attribute(.replyChip, at: 0, effectiveRange: nil) else { return }
        chip.append(NSAttributedString(string: "\u{2009}\(status)\u{2009}", attributes: [
            .font: ReplyStyle.lozenge, .foregroundColor: ReplyStyle.ink(tint), .replyChip: pill, .replyLozenge: ReplyLozenge(tint: tint),
        ]))
        chip.append(NSAttributedString(string: "\u{2009}", attributes: [.font: ReplyStyle.lozenge, .replyChip: pill]))
    }

    private func pullRequest(_ url: URL, _ reference: GitHubReference, number: Int, font: NSFont) -> NSAttributedString {
        let path = "\(reference.owner)/\(reference.repository)/pull/\(number)"
        links.insert(.pullRequest(path))
        let known = context.pullRequests.first { $0.number == number && $0.path == path }
        let strong = ReplyStyle.font(font, .stronglyEmphasized)
        let kind = ReplyLink.Kind.gitHub(url, reference)
        let chip = link(url, title: ReplyLinks.title(of: kind) ?? "#\(number)", font: strong, fill: ReplyStyle.chipFill, symbol: kind.symbol)
        if let known { chip.append(Self.suffix(known.status, font: strong, colour: .secondaryLabelColor)) }
        return chip
    }

    /// The space that opens a chip never breaks, so a chip at the start of a line leaves no tinted gap on the line before.
    /// It widens to make room for the chip's symbol, which the layout manager draws there, so a copy holds no picture.
    private func link(_ url: URL, title: String, font: NSFont, fill: NSColor, symbol: String? = nil, image: NSImage? = nil) -> NSMutableAttributedString {
        let chip = NSMutableAttributedString(
            string: "\u{202F}\(title)\u{2009}",
            attributes: [.font: font, .link: url, .replyChip: ReplyChip(fill: fill, symbol: symbol, image: image)],
        )
        if symbol != nil || image != nil { chip.addAttribute(.kern, value: ReplyStyle.chipIconRoom, range: NSRange(location: 0, length: 1)) }
        return chip
    }

    private static func suffix(_ text: String, font: NSFont, colour: NSColor) -> NSAttributedString {
        NSAttributedString(string: " · \(text)", attributes: [.font: font, .foregroundColor: colour])
    }
}

/// A run of a reply's blocks that one view draws: wrapped text, or a box that scrolls sideways.
/// Its texts never change once built, so a segment may cross from the queue that composed it.
enum ReplySegment: @unchecked Sendable {
    case text(NSAttributedString)
    case code(language: String?, NSAttributedString)
    case table(NSAttributedString)
}

/// Joins a reply's paragraphs, headings, lists, quotes and rules into one text, so a selection runs across them.
struct ReplyComposer {
    let inline: ReplyInline

    func segments(of blocks: [MarkdownBlock]) -> [ReplySegment] {
        var segments: [ReplySegment] = []
        var text = NSMutableAttributedString()
        func flush() {
            guard text.length > 0 else { return }
            segments.append(.text(Self.closed(text)))
            text = NSMutableAttributedString()
        }
        for block in blocks {
            switch block {
            case let .code(language, code):
                flush()
                segments.append(.code(language: language, Self.coloured(code, language: language)))
            case let .table(header, rows):
                flush()
                segments.append(.table(NSAttributedString(attributedString: table(header: header, rows: rows))))
            default:
                if text.length > 0 { text.append(Self.separator(after: text)) }
                text.append(self.text(of: block))
            }
        }
        flush()
        return segments
    }

    /// A known language takes the editor's colours. A diff colours its added and removed lines instead, since no grammar reads it.
    private static func coloured(_ code: String, language: String?) -> NSAttributedString {
        let text = NSMutableAttributedString(string: code, attributes: [.font: ReplyStyle.code, .foregroundColor: NSColor.labelColor])
        guard let language else { return text }
        if language.lowercased() == "diff" {
            colourDiff(text)
        } else if let highlights = FenceHighlights.of(code, fence: language) {
            for highlight in highlights {
                text.addAttribute(.foregroundColor, value: EditorPalette.color(for: highlight.kind), range: highlight.range)
            }
        }
        return text
    }

    private static func colourDiff(_ text: NSMutableAttributedString) {
        let string = text.string as NSString
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length), options: .byLines) { line, range, _, _ in
            guard let line else { return }
            let colour: NSColor? = if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("@@") {
                .secondaryLabelColor
            } else if line.hasPrefix("+") {
                .systemGreen
            } else if line.hasPrefix("-") {
                .systemRed
            } else {
                nil
            }
            if let colour { text.addAttribute(.foregroundColor, value: colour, range: range) }
        }
    }

    /// The break between two blocks belongs to the first, so it carries that block's paragraph style and nothing else.
    private static func separator(after text: NSAttributedString) -> NSAttributedString {
        let last = text.attributes(at: text.length - 1, effectiveRange: nil)
        return NSAttributedString(string: "\n", attributes: last.filter { $0.key == .paragraphStyle || $0.key == .font })
    }

    /// The last paragraph gives up its spacing, so the text ends where its last line does.
    /// The copy can no longer change, so the queue and the main thread may both read it.
    private static func closed(_ text: NSMutableAttributedString) -> NSAttributedString {
        let range = (text.string as NSString).paragraphRange(for: NSRange(location: text.length - 1, length: 0))
        let style = text.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle
        if let last = style?.mutableCopy() as? NSMutableParagraphStyle {
            last.paragraphSpacing = 0
            text.addAttribute(.paragraphStyle, value: last, range: range)
        }
        return NSAttributedString(attributedString: text)
    }

    private func text(of block: MarkdownBlock) -> NSAttributedString {
        switch block {
        case let .paragraph(text):
            return styled(inline.attributed(text), ReplyStyle.plain)
        case let .heading(level, text):
            return styled(inline.attributed(text, font: ReplyStyle.heading(level)), ReplyStyle.plain)
        case let .list(items):
            return list(items)
        case let .quote(text):
            let quote = inline.attributed(text, colour: .secondaryLabelColor)
            quote.addAttribute(.replyQuote, value: true, range: NSRange(location: 0, length: quote.length))
            return styled(quote, ReplyStyle.paragraph {
                $0.firstLineHeadIndent = ReplyStyle.quoteIndent
                $0.headIndent = ReplyStyle.quoteIndent
            })
        case .rule:
            let rule = NSMutableAttributedString(string: "\u{00A0}", attributes: [.font: NSFont.systemFont(ofSize: 1), .replyRule: true])
            return styled(rule, ReplyStyle.paragraph {
                $0.minimumLineHeight = 5
                $0.maximumLineHeight = 5
                $0.lineSpacing = 0
            })
        case .code, .table:
            return NSAttributedString()
        }
    }

    private func styled(_ text: NSMutableAttributedString, _ style: NSParagraphStyle) -> NSAttributedString {
        text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
        return text
    }

    /// Each item is a paragraph whose marker ends at one tab stop and whose text hangs from the next.
    private func list(_ items: [MarkdownBlock.ListItem]) -> NSAttributedString {
        let numbered = items.filter { $0.marker != "•" }.map { ceil(($0.marker as NSString).size(withAttributes: [.font: ReplyStyle.marker]).width) }
        let markerWidth = max(ReplyStyle.markerWidth, numbered.max() ?? 0)
        let result = NSMutableAttributedString()
        for (index, item) in items.enumerated() {
            let indent = CGFloat(item.depth) * ReplyStyle.listIndent
            let hang = indent + markerWidth + ReplyStyle.markerGap
            let line = NSMutableAttributedString(
                string: "\t\(item.marker)\t",
                attributes: [.font: ReplyStyle.marker, .foregroundColor: NSColor.secondaryLabelColor],
            )
            line.append(inline.attributed(item.text))
            if index < items.count - 1 { line.append(NSAttributedString(string: "\n", attributes: [.font: ReplyStyle.body])) }
            result.append(styled(line, ReplyStyle.paragraph(spacing: index < items.count - 1 ? 4 : ReplyStyle.blockSpacing) {
                $0.firstLineHeadIndent = indent
                $0.headIndent = hang
                $0.tabStops = [NSTextTab(textAlignment: .right, location: indent + markerWidth), NSTextTab(textAlignment: .left, location: hang)]
            }))
        }
        return result
    }

    /// One paragraph per row with a tab between cells, and a tab stop where each column starts, so a copy pastes as a table.
    private func table(header: [String], rows: [[String]]) -> NSAttributedString {
        let head = header.map { inline.attributed($0, font: ReplyStyle.tableHeader, labelled: false) }
        let body = rows.map { row in row.map { inline.attributed($0, labelled: false) } }
        var widths = Array(repeating: CGFloat(0), count: ([head] + body).map(\.count).max() ?? 0)
        for line in [head] + body {
            for (column, cell) in line.enumerated() { widths[column] = max(widths[column], ceil(cell.size().width)) }
        }
        var stops: [NSTextTab] = []
        var edge: CGFloat = 0
        for width in widths.dropLast() {
            edge += width + ReplyStyle.columnGap
            stops.append(NSTextTab(textAlignment: .left, location: edge))
        }
        let lines = [head] + body
        let result = NSMutableAttributedString()
        for (index, line) in lines.enumerated() {
            let isLast = index == lines.count - 1 && index > 0
            let row = NSMutableAttributedString()
            for (column, cell) in line.enumerated() {
                if column > 0 { row.append(NSAttributedString(string: "\t", attributes: Self.filler)) }
                row.append(cell)
            }
            if !isLast { row.append(NSAttributedString(string: "\n", attributes: Self.filler)) }
            result.append(styled(row, ReplyStyle.paragraph(spacing: isLast ? 0 : 6) {
                $0.lineSpacing = 0
                $0.tabStops = stops
                $0.lineBreakMode = .byClipping
            }))
            if index == 0 { result.append(Self.tableRule(isLast: body.isEmpty)) }
        }
        return result
    }

    private static var filler: [NSAttributedString.Key: Any] { [.font: ReplyStyle.body] }

    /// The line under a table's header, drawn by `ReplyLayoutManager` in a paragraph one point high.
    private static func tableRule(isLast: Bool) -> NSAttributedString {
        let rule = NSMutableAttributedString(string: isLast ? "\u{00A0}" : "\u{00A0}\n", attributes: [.font: NSFont.systemFont(ofSize: 1), .replyRule: true])
        rule.addAttribute(.paragraphStyle, value: ReplyStyle.paragraph(spacing: isLast ? 0 : 6) {
            $0.lineSpacing = 0
            $0.minimumLineHeight = 1
            $0.maximumLineHeight = 1
        }, range: NSRange(location: 0, length: rule.length))
        return rule
    }
}
