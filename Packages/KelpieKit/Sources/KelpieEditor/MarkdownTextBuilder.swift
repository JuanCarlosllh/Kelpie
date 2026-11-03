import AppKit

/// Where a block sits: inside which text blocks, how far in from their edge, at what list depth and in what colour.
struct MarkdownContext {
    var blocks: [NSTextBlock] = []
    var indent = 0.0
    var level = 0
    var colour = NSColor.labelColor
    var gap = MarkdownStyle.gap
}

/// Appends blocks to one text. TextKit 1 draws no list markers, so markers are text, and every block fills its width,
/// or its lines spread apart and its background never draws.
struct MarkdownTextBuilder {
    private static let bullets = ["•", "◦", "▪"]

    var text = NSMutableAttributedString()
    var links: Set<URL> = []
    private var titles: [(title: String, heading: MarkdownHeading)] = []
    private var code: [MarkdownCode] = []

    mutating func finish() -> MarkdownRendering {
        let headings = zip(HeadingAnchors.slugs(titles.map(\.title)), titles).map { anchor, title in
            MarkdownHeading(anchor: anchor, level: title.heading.level, range: title.heading.range)
        }
        return MarkdownRendering(text: text, headings: headings, code: code, links: links)
    }

    mutating func append(_ blocks: [MarkdownBlock], in context: MarkdownContext) {
        for block in blocks {
            append(block, in: context)
        }
    }

    mutating func append(_ block: MarkdownBlock, in context: MarkdownContext) {
        switch block {
        case let .paragraph(inline): paragraph(inline, font: MarkdownStyle.body, in: context)
        case let .heading(level, inline): heading(level, inline, in: context)
        case let .list(ordered, start, items): list(ordered: ordered, start: start, items: items, in: context)
        case let .quote(inner): quote(inner, in: context)
        case let .code(language, source): codeBlock(language: language, source: source, in: context)
        case let .table(alignments, header, rows): table(alignments: alignments, header: header, rows: rows, in: context)
        case .rule: rule(in: context)
        case let .details(summary, _, inner): details(summary: summary, inner, in: context)
        }
    }

    mutating func paragraph(_ inline: AttributedString, font: NSFont, in context: MarkdownContext, marker: String? = nil, before: Double = 0) {
        let style = Self.style(in: context, before: before)
        let line = NSMutableAttributedString()
        if let marker {
            style.firstLineHeadIndent = 0
            style.tabStops = [
                NSTextTab(textAlignment: .right, location: context.indent - MarkdownStyle.markerGap),
                NSTextTab(textAlignment: .left, location: context.indent),
            ]
            line.append(NSAttributedString(string: "\t" + marker + "\t", attributes: [.font: font, .foregroundColor: context.colour]))
        }
        line.append(self.inline(inline, font: font, colour: context.colour))
        line.append(NSAttributedString(string: "\n", attributes: [.font: font]))
        line.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: line.length))
        text.append(line)
    }

    private mutating func heading(_ level: Int, _ inline: AttributedString, in context: MarkdownContext) {
        let start = text.length
        paragraph(inline, font: MarkdownStyle.heading(level), in: context, before: MarkdownStyle.gap)
        titles.append((String(inline.characters), MarkdownHeading(anchor: "", level: level, range: NSRange(location: start, length: text.length - start - 1))))
    }

    private mutating func list(ordered: Bool, start: Int, items: [MarkdownItem], in context: MarkdownContext) {
        var inner = context
        let numbers = ordered ? items.indices.map { NSAttributedString(string: "\(start + $0).", attributes: [.font: MarkdownStyle.body]).size().width } : []
        inner.indent += max(MarkdownStyle.indent, ((numbers.max() ?? 0) + MarkdownStyle.markerGap).rounded(.up))
        inner.level += 1
        inner.gap = MarkdownStyle.gap / 3
        for (offset, item) in items.enumerated() {
            let bullet = ordered ? "\(start + offset)." : Self.bullets[context.level % Self.bullets.count]
            var rest = item.blocks[...]
            var first = AttributedString()
            if case let .paragraph(inline)? = rest.first {
                first = inline
                rest = rest.dropFirst()
            }
            paragraph(first, font: MarkdownStyle.body, in: inner, marker: item.task.map { $0 ? "☑" : "☐" } ?? bullet)
            append(Array(rest), in: inner)
        }
        widenLastGap(to: context.gap)
    }

    private mutating func quote(_ inner: [MarkdownBlock], in context: MarkdownContext) {
        let block = Self.block(in: context)
        block.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX)
        block.setBorderColor(.separatorColor, for: .minX)
        block.setWidth(MarkdownStyle.padding, type: .absoluteValueType, for: .padding, edge: .minX)
        var quoted = Self.entering(block, from: context)
        quoted.colour = .secondaryLabelColor
        append(inner, in: quoted)
    }

    private mutating func codeBlock(language: String?, source: String, in context: MarkdownContext) {
        let block = Self.block(in: context, tinted: true)
        block.backgroundColor = .quaternarySystemFill
        block.setWidth(MarkdownStyle.padding, type: .absoluteValueType, for: .padding)
        var inside = Self.entering(block, from: context)
        inside.gap = 0
        let style = Self.style(in: inside)
        style.lineHeightMultiple = 1
        let start = text.length
        text.append(NSAttributedString(string: source, attributes: [.font: MarkdownStyle.code, .foregroundColor: NSColor.labelColor, .paragraphStyle: style]))
        code.append(MarkdownCode(language: language, range: NSRange(location: start, length: text.length - start)))
        text.append(NSAttributedString(string: "\n", attributes: [.font: MarkdownStyle.code, .paragraphStyle: style]))
    }

    private mutating func rule(in context: MarkdownContext) {
        let block = Self.block(in: context)
        block.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY)
        block.setBorderColor(.separatorColor, for: .maxY)
        block.setWidth(MarkdownStyle.gap, type: .absoluteValueType, for: .margin, edge: .minY)
        let style = Self.style(in: Self.entering(block, from: context))
        style.lineHeightMultiple = 1
        text.append(NSAttributedString(string: "\u{00A0}\n", attributes: [.font: NSFont.systemFont(ofSize: 1), .paragraphStyle: style]))
    }

    private mutating func details(summary: String, _ inner: [MarkdownBlock], in context: MarkdownContext) {
        paragraph(AttributedString(summary), font: MarkdownStyle.bold(MarkdownStyle.body), in: context)
        append(inner, in: context)
    }

    private mutating func widenLastGap(to gap: Double) {
        guard text.length > 0 else { return }
        let paragraph = (text.string as NSString).paragraphRange(for: NSRange(location: text.length - 1, length: 0))
        guard let style = (text.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle)?
            .mutableCopy() as? NSMutableParagraphStyle else { return }
        style.paragraphSpacing = max(style.paragraphSpacing, gap)
        text.addAttribute(.paragraphStyle, value: style, range: paragraph)
    }

    static func style(in context: MarkdownContext, before: Double = 0) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.textBlocks = context.blocks
        style.firstLineHeadIndent = context.indent
        style.headIndent = context.indent
        style.lineHeightMultiple = MarkdownStyle.lineHeight
        style.paragraphSpacing = context.gap
        style.paragraphSpacingBefore = before
        return style
    }

    /// A block starts at the indent of its context, and what it holds starts at its own edge.
    static func block(in context: MarkdownContext, tinted: Bool = false) -> NSTextBlock {
        let block = tinted ? TintedTextBlock() : NSTextBlock()
        block.setContentWidth(100, type: .percentageValueType)
        block.setWidth(context.indent, type: .absoluteValueType, for: .margin, edge: .minX)
        block.setWidth(context.gap, type: .absoluteValueType, for: .margin, edge: .maxY)
        return block
    }

    static func entering(_ block: NSTextBlock, from context: MarkdownContext) -> MarkdownContext {
        var inner = context
        inner.blocks.append(block)
        inner.indent = 0
        return inner
    }
}

/// AppKit fills a block's background over its margins too, which joins consecutive code blocks and tints a list's indent.
final class TintedTextBlock: NSTextBlock {
    override func drawBackground(withFrame frameRect: NSRect, in _: NSView?, characterRange _: NSRange, layoutManager _: NSLayoutManager) {
        guard let colour = backgroundColor else { return }
        let left = width(for: .margin, edge: .minX)
        let top = width(for: .margin, edge: .minY)
        let inside = NSRect(
            x: frameRect.minX + left,
            y: frameRect.minY + top,
            width: frameRect.width - left - width(for: .margin, edge: .maxX),
            height: frameRect.height - top - width(for: .margin, edge: .maxY),
        )
        colour.setFill()
        NSBezierPath(roundedRect: inside, xRadius: 6, yRadius: 6).fill()
    }
}
