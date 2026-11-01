import AppKit

/// System colours, so the editor follows light and dark mode by itself.
public enum EditorPalette {
    public static func color(for kind: HighlightKind) -> NSColor {
        switch kind {
        case .keyword, .tag: .systemPink
        case .string: .systemRed
        case .comment: .secondaryLabelColor
        case .type: .systemPurple
        case .function, .heading: .systemBlue
        case .number, .constant: .systemOrange
        case .property: .systemTeal
        case .attribute: .systemBrown
        case .link: .linkColor
        case .variable, .operator, .punctuation: .textColor
        }
    }
}
