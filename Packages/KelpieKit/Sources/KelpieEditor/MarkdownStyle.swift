import AppKit
import KelpieCore

extension NSAttributedString.Key {
    /// Marks inline code, whose tint the reader's layout manager draws as high as its text.
    static let inlineCode = NSAttributedString.Key("KelpieInlineCode")
}

/// The reader's measures: a first guess, tuned on screen. Colours are dynamic, so light and dark need no rebuild.
enum MarkdownStyle {
    static let margin = 24.0
    static let indent = 24.0
    static let markerGap = 8.0
    static let gap = 12.0
    static let padding = 16.0
    static let cellPadding = CGSize(width: 12, height: 6)
    static let tableMargin = 8.0
    static let lineHeight = 1.25
    static let inlineCodeOutset = CGSize(width: 3, height: 1)

    static let inlineCode = NSColor(name: "KelpieMarkdownInlineCode") { appearance in
        isDark(appearance) ? NSColor(srgbRed: 0.84, green: 0.73, blue: 0.49, alpha: 1) : NSColor(srgbRed: 0.58, green: 0.36, blue: 0, alpha: 1)
    }

    static let inlineCodeFill = NSColor(name: "KelpieMarkdownInlineCodeFill") { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.1) : NSColor(white: 0, alpha: 0.06)
    }

    static func column(_ width: MarkdownWidth) -> Double {
        switch width {
        case .narrow: 560
        case .medium: 720
        case .wide: 960
        case .full: .infinity
        }
    }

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

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
