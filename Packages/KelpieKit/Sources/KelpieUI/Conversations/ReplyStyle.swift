import AppKit
import KelpieCore

extension NSAttributedString.Key {
    static let replyCode = NSAttributedString.Key("kelpie.reply.code")
    static let replyQuote = NSAttributedString.Key("kelpie.reply.quote")
    static let replyRule = NSAttributedString.Key("kelpie.reply.rule")
    static let replyChip = NSAttributedString.Key("kelpie.reply.chip")
}

/// The pill behind a chip and the symbol before its title. Each chip has its own, so two chips side by side stay two pills.
final class ReplyChip: NSObject, @unchecked Sendable {
    let fill: NSColor
    let symbol: String?

    init(fill: NSColor, symbol: String? = nil) {
        self.fill = fill
        self.symbol = symbol
    }
}

extension ReplyLink.Kind {
    /// What the chip shows before its title. A worker's chip shows none, since its words already name it.
    var symbol: String? {
        switch self {
        case .worker: nil
        case .jiraIssue: "ticket"
        case let .gitHub(_, reference):
            switch reference.item {
            case .pullRequest: "arrow.triangle.pull"
            case .issue: "smallcircle.filled.circle"
            case .commit: "circle.and.line.horizontal"
            case .file: "doc.text"
            }
        case .confluence: "doc.richtext"
        case .web: "globe"
        }
    }
}

/// The fonts, colours and spacing of a reply, which follow the text styles SwiftUI gives the rows around it.
/// Nothing here belongs to the main actor, because replies are composed and laid out on a background queue.
enum ReplyStyle {
    static let blockSpacing: CGFloat = 8
    static let lineSpacing: CGFloat = 2
    static let listIndent: CGFloat = 18
    static let markerWidth: CGFloat = 14
    static let markerGap: CGFloat = 6
    static let quoteIndent: CGFloat = 13
    static let columnGap: CGFloat = 16
    static let boxPadding: CGFloat = 10
    static let pillRadius: CGFloat = 4
    /// The room a chip's opening space makes for its symbol, and the symbol's size within it.
    static let chipIconRoom: CGFloat = 17
    static let chipIconSize: CGFloat = 13
    /// How far inline code's pill reaches past its text on each side.
    static let codeOutset: CGFloat = 2
    static let boxHeader: CGFloat = 26

    /// A font and a paragraph style never change once made, which the compiler cannot see.
    nonisolated(unsafe) static let body = NSFont.preferredFont(forTextStyle: .body)
    nonisolated(unsafe) static let tableHeader = NSFont.systemFont(ofSize: body.pointSize, weight: .semibold)
    nonisolated(unsafe) static let marker = NSFont.monospacedDigitSystemFont(ofSize: body.pointSize, weight: .regular)
    nonisolated(unsafe) static let code = NSFont.monospacedSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .regular)
    nonisolated(unsafe) static let caption = NSFont.monospacedSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .regular)

    static let inlineCodeFill = tint(0.08)
    static let chipFill = tint(0.07)
    static let attentionChipFill = NSColor.systemOrange.withAlphaComponent(0.16)
    static let codeBoxFill = tint(0.05)
    /// Behind the user's messages: a shade apart from the background, so the user's turns read as cards, not as bubbles.
    static let messageFill = tint(0.07)
    static let tableBoxFill = tint(0.03)
    static let boxBorder = tint(0.12)
    static let quoteBar = tint(0.15)

    static let attention = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let rgb = StatusPalette.foreground(.orange, isDark: isDark, increasedContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
        return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    static func heading(_ level: Int) -> NSFont {
        switch level {
        case 1: headings[0]
        case 2: headings[1]
        default: headings[2]
        }
    }

    private nonisolated(unsafe) static let headings = [
        NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .title3).pointSize, weight: .semibold),
        NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .headline).pointSize, weight: .bold),
        NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .subheadline).pointSize, weight: .semibold),
    ]

    /// The label colour at `opacity`, in both appearances, as SwiftUI's `Color.primary.opacity` gives.
    static func tint(_ opacity: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(white: isDark ? 1 : 0, alpha: 0.85 * opacity)
        }
    }

    static func font(_ base: NSFont, _ intent: InlinePresentationIntent) -> NSFont {
        var font = intent.contains(.code) ? NSFont.monospacedSystemFont(ofSize: base.pointSize, weight: .regular) : base
        var traits = font.fontDescriptor.symbolicTraits
        if intent.contains(.stronglyEmphasized) { traits.insert(.bold) }
        if intent.contains(.emphasized) { traits.insert(.italic) }
        if traits != font.fontDescriptor.symbolicTraits {
            font = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: base.pointSize) ?? font
        }
        return font
    }

    static func paragraph(spacing: CGFloat = blockSpacing, _ change: (NSMutableParagraphStyle) -> Void = { _ in }) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.paragraphSpacing = spacing
        change(style)
        return style
    }

    nonisolated(unsafe) static let plain = paragraph()
}
