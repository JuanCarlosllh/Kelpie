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
}
