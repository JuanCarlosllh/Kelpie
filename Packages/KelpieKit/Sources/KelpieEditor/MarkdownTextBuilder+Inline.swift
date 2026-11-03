import AppKit

extension MarkdownTextBuilder {
    mutating func table(
        alignments: [PresentationIntent.TableColumn.Alignment], header: [AttributedString], rows: [[AttributedString]], in context: MarkdownContext,
    ) {
        let table = NSTextTable()
        table.numberOfColumns = max(alignments.count, 1)
        table.setContentWidth(100, type: .percentageValueType)
        table.setWidth(context.indent, type: .absoluteValueType, for: .margin, edge: .minX)
        table.setWidth(MarkdownStyle.tableMargin, type: .absoluteValueType, for: .margin, edge: .minY)
        for (row, cells) in ([header] + rows).enumerated() {
            let font = row == 0 ? MarkdownStyle.bold(MarkdownStyle.body) : MarkdownStyle.body
            for (column, cell) in cells.enumerated() {
                let block = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1)
                Self.frame(block, closing: column == cells.count - 1, last: row == rows.count, below: context.gap + MarkdownStyle.tableMargin)
                for edge in [NSRectEdge.minX, .maxX] {
                    block.setWidth(MarkdownStyle.cellPadding.width, type: .absoluteValueType, for: .padding, edge: edge)
                }
                for edge in [NSRectEdge.minY, .maxY] {
                    block.setWidth(MarkdownStyle.cellPadding.height, type: .absoluteValueType, for: .padding, edge: edge)
                }
                if row == 0 { block.backgroundColor = .quaternarySystemFill }
                var inside = Self.entering(block, from: context)
                inside.gap = 0
                let style = Self.style(in: inside)
                style.alignment = Self.alignment(of: column, in: alignments)
                let line = NSMutableAttributedString(attributedString: inline(cell, font: font, colour: context.colour))
                line.append(NSAttributedString(string: "\n", attributes: [.font: font]))
                line.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: line.length))
                text.append(line)
            }
        }
    }

    /// Collapsed borders drop every bottom margin of a table, so each cell draws its top and left edges and the outer cells the rest.
    private static func frame(_ block: NSTextTableBlock, closing: Bool, last: Bool, below: Double) {
        block.setBorderColor(.separatorColor)
        let edges: [NSRectEdge] = [.minX, .minY] + (closing ? [.maxX] : []) + (last ? [.maxY] : [])
        for edge in edges {
            block.setWidth(1, type: .absoluteValueType, for: .border, edge: edge)
        }
        if last { block.setWidth(below, type: .absoluteValueType, for: .margin, edge: .maxY) }
    }

    /// An image whose file loads becomes an attachment, once however many runs its alt text has. Otherwise the alt text shows,
    /// as a link when the image is on the web.
    mutating func inline(_ source: AttributedString, font: NSFont, colour: NSColor) -> NSAttributedString {
        let result = NSMutableAttributedString()
        var shown: URL?
        for run in source.runs {
            var attributes = attributes(of: run, font: font, colour: colour)
            if let image = run.imageURL {
                guard image != shown else { continue }
                if let picture = Self.picture(image, font: font) {
                    result.append(picture)
                    shown = image
                    continue
                }
                if attributes[.link] == nil, ["http", "https"].contains(image.scheme?.lowercased()) {
                    attributes[.link] = image
                    links.insert(image)
                }
            }
            result.append(NSAttributedString(string: String(source[run.range].characters), attributes: attributes))
        }
        Self.makeRoom(aroundCodeIn: result)
        return result
    }

    /// The tint of inline code reaches past its text, so the characters on either side move away by as much.
    private static func makeRoom(aroundCodeIn text: NSMutableAttributedString) {
        var code: [NSRange] = []
        text.enumerateAttribute(.inlineCode, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if value != nil { code.append(range) }
        }
        let string = text.string as NSString
        for range in code {
            let ends = [range.location > 0 ? range.location - 1 : nil, NSMaxRange(range) - 1].compactMap(\.self)
            for end in ends {
                text.addAttribute(.kern, value: MarkdownStyle.inlineCodeOutset.width, range: string.rangeOfComposedCharacterSequence(at: end))
            }
        }
    }

    private mutating func attributes(of run: AttributedString.Runs.Run, font: NSFont, colour: NSColor) -> [NSAttributedString.Key: Any] {
        let intent = run.inlinePresentationIntent ?? []
        var attributes: [NSAttributedString.Key: Any] = [.foregroundColor: colour]
        if intent.contains(.code) {
            attributes[.font] = NSFont.monospacedSystemFont(ofSize: font.pointSize * 0.875, weight: .regular)
            attributes[.foregroundColor] = MarkdownStyle.inlineCode
            attributes[.inlineCode] = true
        } else {
            var traits: NSFontDescriptor.SymbolicTraits = []
            if intent.contains(.stronglyEmphasized) { traits.insert(.bold) }
            if intent.contains(.emphasized) { traits.insert(.italic) }
            attributes[.font] = traits.isEmpty ? font : MarkdownStyle.adding(traits, to: font)
        }
        if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if let link = run.link {
            attributes[.link] = link
            links.insert(link)
        }
        return attributes
    }

    /// Never wider than the medium column, and never larger than its pixels.
    private static func picture(_ url: URL, font: NSFont) -> NSAttributedString? {
        guard url.isFileURL, let image = MarkdownImages.load(url, maxPixels: Int(MarkdownStyle.column(.medium) * 2)) else { return nil }
        let width = min(Double(image.width), MarkdownStyle.column(.medium))
        let size = CGSize(width: width, height: width * Double(image.height) / Double(image.width))
        let attachment = NSTextAttachment()
        attachment.image = NSImage(cgImage: image, size: size)
        attachment.bounds = CGRect(origin: .zero, size: size)
        let picture = NSMutableAttributedString(attachment: attachment)
        picture.addAttribute(.font, value: font, range: NSRange(location: 0, length: picture.length))
        return picture
    }

    private static func alignment(of column: Int, in alignments: [PresentationIntent.TableColumn.Alignment]) -> NSTextAlignment {
        switch alignments.indices.contains(column) ? alignments[column] : .left {
        case .center: .center
        case .right: .right
        default: .left
        }
    }
}
