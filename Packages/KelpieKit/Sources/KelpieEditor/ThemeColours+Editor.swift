import AppKit
import KelpieCore

extension ThemeColours {
    /// Kinds a theme leaves out take the colour that the macOS palette gives them too.
    func colour(for kind: HighlightKind) -> RGB {
        if let own = syntax[kind.rawValue] { return own }
        return switch kind {
        case .constant: colour(for: .number)
        case .tag: colour(for: .keyword)
        case .heading, .link: colour(for: .function)
        default: foreground
        }
    }
}

extension RGB {
    var color: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}
