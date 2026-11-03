import AppKit

/// The reader's measures: a first guess, tuned on screen. Colours are dynamic system colours, so light and dark need no rebuild.
enum MarkdownStyle {
    static let column = 720.0
    static let margin = 24.0
    static let indent = 24.0
    static let gap = 12.0
    static let padding = 12.0
    static let lineHeight = 1.25

    static var body: NSFont {
        .systemFont(ofSize: 16)
    }

    static var code: NSFont {
        .monospacedSystemFont(ofSize: 13, weight: .regular)
    }

    static func heading(_ level: Int) -> NSFont {
        let sizes = [28.0, 22, 18, 16, 14, 13]
        return bold(.systemFont(ofSize: sizes[min(max(level, 1), sizes.count) - 1]))
    }

    static func bold(_ font: NSFont) -> NSFont {
        adding(.bold, to: font)
    }

    static func adding(_ traits: NSFontDescriptor.SymbolicTraits, to font: NSFont) -> NSFont {
        NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(traits)), size: font.pointSize) ?? font
    }
}
