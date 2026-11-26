import AppKit
import KelpieCore
import enum KelpieEditor.EditorPalette
import enum KelpieEditor.FenceHighlights

/// A run of a reply's blocks that one view draws: wrapped text, or a box that scrolls sideways.
/// Its texts never change once built, so a segment may cross from the queue that composed it.
enum ReplySegment: @unchecked Sendable {
    case text(NSAttributedString)
    case code(language: String?, NSAttributedString)
    case table(NSAttributedString)
    case callout(CalloutKind, NSAttributedString)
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
            case let .callout(kind, body):
                flush()
                segments.append(.callout(kind, callout(kind, body: body)))
            default:
                let isFirst = text.length == 0
                if !isFirst { text.append(Self.separator(after: text)) }
                text.append(self.text(of: block, isFirst: isFirst))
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

    private func text(of block: MarkdownBlock, isFirst: Bool) -> NSAttributedString {
        switch block {
        case let .paragraph(text):
            return styled(inline.attributed(text), ReplyStyle.plain)
        case let .heading(level, text):
            return styled(inline.attributed(text, font: ReplyStyle.heading(level)), ReplyStyle.paragraph {
                $0.paragraphSpacingBefore = isFirst ? 0 : ReplyStyle.headingSpace(level)
            })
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
        case .code, .table, .callout:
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
            let line = Self.marker(of: item)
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

    /// A checklist item's box, drawn where its widened space makes room, takes the place of its bullet and brackets.
    private static func marker(of item: MarkdownBlock.ListItem) -> NSMutableAttributedString {
        let attributes: [NSAttributedString.Key: Any] = [.font: ReplyStyle.marker, .foregroundColor: NSColor.secondaryLabelColor]
        guard let checked = item.checked else { return NSMutableAttributedString(string: "\t\(item.marker)\t", attributes: attributes) }
        let box = ReplyChip(
            fill: .clear, symbol: checked ? "checkmark.square.fill" : "square", symbolColour: checked ? .controlAccentColor : .secondaryLabelColor,
        )
        let line = NSMutableAttributedString(string: "\t", attributes: attributes)
        line.append(NSAttributedString(string: "\u{202F}", attributes: attributes.merging([.replyChip: box, .kern: ReplyStyle.markerWidth - 4]) { $1 }))
        line.append(NSAttributedString(string: "\t", attributes: attributes))
        return line
    }

    /// Its kind's symbol and name in its colour, then its text, which the callout's box wraps.
    private func callout(_ kind: CalloutKind, body: String) -> NSAttributedString {
        let ink = ReplyStyle.ink(kind.tint)
        let text = NSMutableAttributedString(string: "\u{202F}", attributes: [
            .font: ReplyStyle.body, .replyChip: ReplyChip(fill: .clear, symbol: kind.symbol, symbolColour: ink), .kern: ReplyStyle.chipIconRoom,
        ])
        text.append(NSAttributedString(string: kind.title, attributes: [.font: ReplyStyle.font(ReplyStyle.body, .stronglyEmphasized), .foregroundColor: ink]))
        if !body.isEmpty {
            text.append(NSAttributedString(string: "\u{2028}", attributes: [.font: ReplyStyle.body]))
            text.append(inline.attributed(body))
        }
        return styled(text, ReplyStyle.paragraph(spacing: 0))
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
            if !isLast {
                let ruled = index > 0 && index < lines.count - 1
                row.append(NSAttributedString(string: "\n", attributes: ruled ? Self.filler.merging([.replyRowRule: true]) { $1 } : Self.filler))
            }
            if index == 0 { row.addAttribute(.replyTableHeader, value: true, range: NSRange(location: 0, length: row.length)) }
            result.append(styled(row, ReplyStyle.paragraph(spacing: isLast ? 0 : ReplyStyle.rowSpacing) {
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
        rule.addAttribute(.paragraphStyle, value: ReplyStyle.paragraph(spacing: isLast ? 0 : ReplyStyle.rowSpacing) {
            $0.lineSpacing = 0
            $0.minimumLineHeight = 1
            $0.maximumLineHeight = 1
        }, range: NSRange(location: 0, length: rule.length))
        return rule
    }
}
