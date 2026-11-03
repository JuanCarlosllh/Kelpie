import AppKit

/// A background colour fills the whole line, so the inline code of wrapped lines would join into one band.
/// This tint is as high as the code's text, and draws before the selection so the selection shows over it.
final class MarkdownLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        tintInlineCode(in: glyphsToShow, at: origin)
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }

    private func tintInlineCode(in glyphsToShow: NSRange, at origin: NSPoint) {
        guard let storage = textStorage else { return }
        let outset = MarkdownStyle.inlineCodeOutset
        MarkdownStyle.inlineCodeFill.setFill()
        storage.enumerateAttribute(.inlineCode, in: characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)) { value, range, _ in
            guard value != nil, let font = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont else { return }
            let code = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            enumerateLineFragments(forGlyphRange: code) { line, _, container, lineGlyphs, _ in
                let part = NSIntersectionRange(lineGlyphs, code)
                let baseline = line.minY + self.location(forGlyphAt: part.location).y
                let bounds = self.boundingRect(forGlyphRange: part, in: container)
                let last = self.characterIndexForGlyph(at: NSMaxRange(part) - 1)
                let kern = (storage.attribute(.kern, at: last, effectiveRange: nil) as? NSNumber)?.doubleValue ?? 0
                let tint = NSRect(
                    x: bounds.minX - outset.width + origin.x,
                    y: baseline - font.ascender - outset.height + origin.y,
                    width: bounds.width - kern + 2 * outset.width,
                    height: font.ascender - font.descender + 2 * outset.height,
                )
                NSBezierPath(roundedRect: tint, xRadius: 4, yRadius: 4).fill()
            }
        }
    }
}
