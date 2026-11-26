import AppKit
import KelpieCore

extension NSAttributedString.Key {
    static let replyCode = NSAttributedString.Key("kelpie.reply.code")
    static let replyQuote = NSAttributedString.Key("kelpie.reply.quote")
    static let replyRule = NSAttributedString.Key("kelpie.reply.rule")
    static let replyChip = NSAttributedString.Key("kelpie.reply.chip")
    static let replyLozenge = NSAttributedString.Key("kelpie.reply.lozenge")
    static let replyTableHeader = NSAttributedString.Key("kelpie.reply.tableHeader")
    static let replyRowRule = NSAttributedString.Key("kelpie.reply.rowRule")
}

/// The status inside a chip, on a pill of its own in its category's colour.
final class ReplyLozenge: NSObject, @unchecked Sendable {
    let tint: StatusTint

    init(tint: StatusTint) {
        self.tint = tint
    }
}

extension GitHubItem {
    var stateLabel: String {
        switch state {
        case .open: "Open"
        case .draft: "Draft"
        case .merged: "Merged"
        case .closed: "Closed"
        }
    }

    /// GitHub's colours: green while open, grey for a draft, purple once merged or a closed issue, red for a closed pull request.
    var stateTint: StatusTint {
        switch state {
        case .open: .green
        case .draft: .gray
        case .merged: .purple
        case .closed: kind == .issue ? .purple : .red
        }
    }
}

extension CalloutKind {
    var title: String {
        rawValue.capitalized
    }

    var symbol: String {
        switch self {
        case .note: "info.circle"
        case .tip: "lightbulb"
        case .important: "exclamationmark.bubble"
        case .warning: "exclamationmark.triangle"
        case .caution: "exclamationmark.octagon"
        }
    }

    /// GitHub's colours for its alerts, from the measured `StatusPalette`.
    var tint: StatusTint {
        switch self {
        case .note: .blue
        case .tip: .green
        case .important: .purple
        case .warning: .orange
        case .caution: .red
        }
    }
}

extension IssueStatusCategory {
    /// Jira's colours for its categories: grey for to do, blue for in progress, green for done.
    var statusTint: StatusTint {
        switch self {
        case .toDo, .unknown: .gray
        case .inProgress: .blue
        case .done: .green
        }
    }
}

/// The pill behind a chip and the symbol before its title. Each chip has its own, so two chips side by side stay two pills.
/// An image, such as Jira's icon for the issue's type, takes the symbol's place.
/// A chip with live data carries the card that hovering it shows.
final class ReplyChip: NSObject, @unchecked Sendable {
    let fill: NSColor
    let symbol: String?
    let symbolColour: NSColor
    let image: NSImage?
    let card: ReplyCard?

    init(fill: NSColor, symbol: String? = nil, symbolColour: NSColor = .controlAccentColor, image: NSImage? = nil, card: ReplyCard? = nil) {
        self.fill = fill
        self.symbol = symbol
        self.symbolColour = symbolColour
        self.image = image
        self.card = card
    }
}

extension ToolKind {
    var symbol: String {
        switch self {
        case .shell: "terminal"
        case .read: "doc.text"
        case .edit: "pencil"
        case .search: "magnifyingglass"
        case .web: "globe"
        case .skill: "sparkles"
        case .mcp: "puzzlepiece.extension"
        case .other: "wrench.and.screwdriver"
        }
    }
}

/// What the card over a chip shows: what the chip knows, and for a Jira issue the details it reads on the first hover.
enum ReplyCard: Equatable, Sendable {
    case jira(JiraIssueKey, ReplyContext.JiraChip)
    /// The reference names the owner too, such as `acme/kelpie#412`.
    case gitHub(String, GitHubItem)
}

extension ReplyLink.Kind {
    /// What the chip shows before its title. A worker's chip shows none, since its words already name it.
    var symbol: String? {
        switch self {
        case .worker: nil
        case .jiraIssue, .jiraKey: "ticket"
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
    static let lineSpacing: CGFloat = 3
    static let listIndent: CGFloat = 18
    static let markerWidth: CGFloat = 14
    static let markerGap: CGFloat = 6
    static let quoteIndent: CGFloat = 13
    static let columnGap: CGFloat = 24
    static let rowSpacing: CGFloat = 8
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
    static let tableHeaderFill = tint(0.04)
    static let rowRule = tint(0.08)
    static let boxBorder = tint(0.12)
    static let quoteBar = tint(0.15)

    static let attention = ink(.orange)
    /// The status in a chip is smaller than its title, as a label beside it.
    nonisolated(unsafe) static let lozenge = NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .subheadline).pointSize, weight: .semibold)

    /// The measured `StatusPalette` colour of a status, dark enough to read in both appearances.
    static func ink(_ tint: StatusTint) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = StatusPalette.foreground(tint, isDark: isDark, increasedContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        }
    }

    /// Lighter than a status's pill, since a callout's fill sits behind whole lines of text.
    static func calloutFill(_ tint: StatusTint) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = StatusPalette.foreground(tint, isDark: isDark, increasedContrast: false)
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: isDark ? 0.16 : 0.07)
        }
    }

    static func lozengeFill(_ tint: StatusTint) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = StatusPalette.foreground(tint, isDark: isDark, increasedContrast: false)
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: isDark ? 0.3 : 0.14)
        }
    }

    static func heading(_ level: Int) -> NSFont {
        switch level {
        case 1: headings[0]
        case 2: headings[1]
        default: headings[2]
        }
    }

    /// A step of size between levels, and none smaller than the body, so the smallest heading still reads as one.
    private nonisolated(unsafe) static let headings = [
        NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .title2).pointSize, weight: .semibold),
        NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .title3).pointSize, weight: .semibold),
        NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .headline).pointSize, weight: .semibold),
    ]

    /// The room above a heading that follows other text, on top of the spacing below that text.
    static func headingSpace(_ level: Int) -> CGFloat {
        switch level {
        case 1: 10
        case 2: 8
        default: 6
        }
    }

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
