import AppKit

extension NSLayoutManager {
    /// From the first line fragment of the characters to their last, so a wrapped line counts whole.
    func fragments(of characters: NSRange, used: Bool = false) -> NSRect {
        let ends = [characters.location, max(characters.location, NSMaxRange(characters) - 1)].map { character in
            let glyph = glyphIndexForCharacter(at: character)
            return used ? lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil) : lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        return ends[0].union(ends[1])
    }

    /// From the top of the text, below any gap, to the bottom of the last fragment, so padding below a header stays in its band.
    func band(of characters: NSRange) -> NSRect {
        let used = fragments(of: characters, used: true)
        return NSRect(x: used.minX, y: used.minY, width: used.width, height: fragments(of: characters).maxY - used.minY)
    }
}
