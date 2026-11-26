import AppKit
import KelpieCore

/// The draft lives in the model as plain text. The field shows each link in it as a chip, and a chip reads back as its link.
@MainActor
enum DraftText {
    static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)

    static var attributes: [NSAttributedString.Key: Any] {
        attributes(shell: false)
    }

    static func attributes(shell: Bool) -> [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: shell ? NSColor.systemOrange : NSColor.labelColor]
    }

    static func attributed(_ text: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        var rest = text.startIndex
        for link in ReplyLinks.scan(text, names: []) {
            guard let url = link.kind.url else { continue }
            result.append(NSAttributedString(string: String(text[rest ..< link.range.lowerBound]), attributes: attributes))
            result.append(chip(url))
            rest = link.range.upperBound
        }
        result.append(NSAttributedString(string: String(text[rest...]), attributes: attributes))
        return result
    }

    static func plain(_ attributed: NSAttributedString) -> String {
        var text = ""
        let whole = NSRange(location: 0, length: attributed.length)
        attributed.enumerateAttribute(.attachment, in: whole) { value, range, _ in
            if let chip = value as? LinkChip {
                text += chip.url.absoluteString
            } else {
                text += attributed.attributedSubstring(from: range).string.replacingOccurrences(of: "\u{FFFC}", with: "")
            }
        }
        return text
    }

    static func chip(_ url: URL) -> NSAttributedString {
        let chip = NSMutableAttributedString(attachment: LinkChip(url: url, font: font))
        chip.addAttributes(attributes.merging([.toolTip: url.absoluteString]) { $1 }, range: NSRange(location: 0, length: chip.length))
        return chip
    }
}

/// A link drawn as a rounded label, which the text view moves and deletes as one character.
final class LinkChip: NSTextAttachment {
    let url: URL

    init(url: URL, font: NSFont) {
        self.url = url
        super.init(data: nil, ofType: nil)
        let kind = ReplyLinks.kind(of: url)
        let label = NSAttributedString(string: ReplyLinks.title(of: kind) ?? ReplyLinks.title(of: url), attributes: [
            .font: NSFont.systemFont(ofSize: font.pointSize - 1, weight: .medium), .foregroundColor: NSColor.controlAccentColor,
        ])
        let symbol = NSImage(systemSymbolName: kind.symbol ?? "link", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: font.pointSize - 3, weight: .semibold).applying(.init(paletteColors: [.controlAccentColor])))
        let labelSize = label.size()
        let symbolWidth = symbol.map { $0.size.width + 4 } ?? 0
        let size = NSSize(width: ceil(labelSize.width + symbolWidth + 12), height: ceil(font.ascender - font.descender) + 2)
        image = NSImage(size: size, flipped: false) { rect in
            ReplyStyle.chipFill.setFill()
            NSBezierPath(roundedRect: rect, xRadius: ReplyStyle.pillRadius, yRadius: ReplyStyle.pillRadius).fill()
            if let symbol {
                symbol.draw(at: NSPoint(x: 6, y: ((rect.height - symbol.size.height) / 2).rounded()), from: .zero, operation: .sourceOver, fraction: 1)
            }
            label.draw(at: NSPoint(x: 6 + symbolWidth, y: (rect.height - labelSize.height) / 2))
            return true
        }
        bounds = NSRect(x: 0, y: ((font.capHeight - size.height) / 2).rounded(), width: size.width, height: size.height)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
