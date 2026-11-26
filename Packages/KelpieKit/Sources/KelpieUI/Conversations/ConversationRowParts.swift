import AppKit
import KelpieCore

/// A part of a row whose text comes in pages, which it adds and takes away as the screen moves.
@MainActor
protocol PagedPart: NSView {
    /// Both ranges are measured from the part's top.
    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>)
}

/// The pages of one text inside the view that frames them.
@MainActor
final class PageSet {
    weak var delegate: NSTextViewDelegate?
    private let text: TextStack
    private let origin: NSPoint
    private let prepare: (ReplyTextView) -> Void
    private var attached: [Int: ReplyTextView] = [:]

    init(_ text: TextStack, at origin: NSPoint, prepare: @escaping (ReplyTextView) -> Void = { _ in }) {
        self.text = text
        self.origin = origin
        self.prepare = prepare
    }

    /// The ranges are measured from the top of `container`.
    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>, in container: NSView) {
        for (index, page) in text.pages.enumerated() {
            let span = origin.y + page.top ... origin.y + page.top + page.height
            if span.overlaps(shown), attached[index] == nil {
                let view = text.view(of: page)
                prepare(view)
                view.delegate = delegate
                view.setFrameOrigin(NSPoint(x: origin.x, y: origin.y + page.top))
                container.addSubview(view)
                attached[index] = view
            } else if !span.overlaps(kept), let view = attached.removeValue(forKey: index) {
                view.removeFromSuperview()
            }
        }
    }
}

/// The user's message: its text and code composed as a reply's are, on a card that hugs them at the row's trailing edge.
@MainActor
final class MessageCard {
    nonisolated static let padding = NSSize(width: 14, height: 10)
    /// The room a card leaves at the leading edge, so the two sides of the conversation tell apart.
    nonisolated static let lead: CGFloat = 60
    static let radius: CGFloat = 14

    /// A message taller than this many lines of text folds, and shows `foldedLines` of them until its row opens.
    nonisolated static let foldsAfter: CGFloat = 12
    nonisolated static let foldedLines: CGFloat = 8
    nonisolated(unsafe) static let line = ceil(NSLayoutManager().defaultLineHeight(for: ReplyStyle.body)) + ReplyStyle.lineSpacing

    let content: ReplyLayout
    let frame: NSRect
    let spoken: String
    let isFoldable: Bool
    let isFolded: Bool
    /// How much of the content shows: all of it, or the first lines of a folded message.
    let visibleHeight: CGFloat
    private var shown: MessageCardView?

    /// A code box or a table spans the card's widest, since it scrolls sideways. Text alone lets the card hug its longest line.
    nonisolated init(_ segments: [ReplySegment], spoken message: String, width: CGFloat, isOpen: Bool = false, unfolded: Set<Int> = []) {
        let inner = max(40, width - Self.lead - 2 * Self.padding.width)
        content = ReplyLayout(segments, width: inner, unfolded: unfolded)
        let used = content.parts.map { placed -> CGFloat in
            guard case let .page(stack, _) = placed.part else { return inner }
            return stack.usedWidth.rounded(.up)
        }.max() ?? 0
        isFoldable = content.height > Self.foldsAfter * Self.line
        isFolded = isFoldable && !isOpen
        visibleHeight = isFolded ? (Self.foldedLines * Self.line).rounded() : content.height
        let footer = isFoldable ? ReplyBox.footer : 0
        let size = NSSize(
            width: max(min(inner, used), isFoldable ? 80 : 0) + 2 * Self.padding.width,
            height: visibleHeight + footer + 2 * Self.padding.height,
        )
        frame = NSRect(x: width - size.width, y: 0, width: size.width, height: size.height)
        spoken = "You: \(message)"
    }

    func view() -> MessageCardView {
        if let shown { return shown }
        let view = MessageCardView(self)
        shown = view
        return view
    }
}

/// The card's fill behind a row of its own, which draws the message's parts as a reply's row draws a reply's.
/// A folded message shows its first lines fading out, above a button that opens it.
final class MessageCardView: FlippedView, PagedPart {
    let content = ReplyRowView()
    var toggleFold: () -> Void = {}
    private let visible = FlippedView()

    init(_ card: MessageCard) {
        super.init(frame: card.frame)
        wantsLayer = true
        layer?.cornerRadius = MessageCard.radius
        layer?.cornerCurve = .continuous
        visible.frame = NSRect(x: MessageCard.padding.width, y: MessageCard.padding.height, width: card.content.width, height: card.visibleHeight)
        visible.wantsLayer = true
        visible.layer?.masksToBounds = true
        if card.isFolded { visible.layer?.mask = FoldFade.mask(for: visible.bounds) }
        content.showsHoverBar = false
        content.frame = NSRect(origin: .zero, size: NSSize(width: card.content.width, height: card.content.height))
        visible.addSubview(content)
        addSubview(visible)
        if card.isFoldable {
            let button = FoldFade.button(card.isFolded ? "Show more" : "Show less", target: self, action: #selector(fold))
            button.setFrameOrigin(NSPoint(x: MessageCard.padding.width - 2, y: visible.frame.maxY + 2))
            addSubview(button)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(card.spoken)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        layer?.backgroundColor = ReplyStyle.messageFill.cgColor
    }

    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>) {
        let top = MessageCard.padding.height
        content.reveal((shown.lowerBound - top) ... (shown.upperBound - top), keeping: (kept.lowerBound - top) ... (kept.upperBound - top))
    }

    @objc private func fold() {
        toggleFold()
    }
}

/// What a folded message or code box shares: its text fading out at the bottom, and the button that opens or folds it.
@MainActor
enum FoldFade {
    /// An alpha mask, so the fade shows whatever lies behind the text in either appearance.
    static func mask(for bounds: NSRect) -> CALayer {
        let mask = CAGradientLayer()
        mask.frame = bounds
        mask.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        mask.locations = [0, NSNumber(value: Double(max(0, 1 - 28 / max(bounds.height, 1)))), 1]
        return mask
    }

    static func button(_ title: String, target: AnyObject, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.isBordered = false
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .medium),
            .foregroundColor: NSColor.controlAccentColor,
        ])
        button.sizeToFit()
        button.frame.size.height = ReplyBox.footer - 4
        return button
    }
}

/// The tools run between two replies: one line that says how many, which unfolds to a line per call.
@MainActor
final class ToolsBox {
    static let header: CGFloat = 16
    static let indent: CGFloat = 12
    static let gap: CGFloat = 4

    let title: String
    /// The symbols of the kinds of tool the calls use, at most three, in the order they first ran.
    let symbols: [String]
    let isOpen: Bool
    /// Nil while the row is folded.
    let lines: TextStack?
    let height: CGFloat
    private var shown: ToolsView?

    init(_ calls: [ToolCall], isOpen: Bool, width: CGFloat) {
        title = Self.summary(of: calls)
        symbols = Array(calls.map(\.kind.symbol).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(3))
        self.isOpen = isOpen
        if isOpen {
            let lines = TextStack(Self.lines(of: calls), wrappingAt: max(40, width - Self.indent))
            self.lines = lines
            height = Self.header + Self.gap + lines.size.height
        } else {
            lines = nil
            height = Self.header
        }
    }

    func view(width: CGFloat) -> ToolsView {
        if let shown { return shown }
        let view = ToolsView(self, width: width)
        shown = view
        return view
    }

    /// One line per call: its kind's symbol, drawn where the opening space makes room, its name, and what it worked on in monospace.
    private static func lines(of calls: [ToolCall]) -> NSAttributedString {
        let style = ReplyStyle.paragraph(spacing: 3) {
            $0.lineSpacing = 0
            $0.lineBreakMode = .byTruncatingMiddle
        }
        let name: [NSAttributedString.Key: Any] = [
            .font: NSFont.preferredFont(forTextStyle: .caption1), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style,
        ]
        let text = NSMutableAttributedString()
        for (index, call) in calls.enumerated() {
            if index > 0 { text.append(NSAttributedString(string: "\n", attributes: name)) }
            let marker = ReplyChip(fill: .clear, symbol: call.kind.symbol, symbolColour: .secondaryLabelColor)
            text.append(NSAttributedString(string: "\u{202F}", attributes: name.merging([.replyChip: marker, .kern: ReplyStyle.chipIconRoom]) { $1 }))
            text.append(NSAttributedString(string: call.title, attributes: name))
            if let subject = call.subject {
                text.append(NSAttributedString(string: "  ", attributes: name))
                text.append(NSAttributedString(
                    string: subject,
                    attributes: name.merging([.font: ReplyStyle.caption, .foregroundColor: NSColor.labelColor]) { $1 },
                ))
            }
        }
        return text
    }

    /// Such as "Used 3 tools · Atlassian, Bash".
    static func summary(of calls: [ToolCall]) -> String {
        var names: [String] = []
        for call in calls {
            let name = call.label.components(separatedBy: " · ").first ?? call.name
            if !names.contains(name) { names.append(name) }
        }
        let count = calls.count == 1 ? "Used 1 tool" : "Used \(calls.count) tools"
        return "\(count) · \(names.prefix(3).joined(separator: ", "))"
    }
}

/// A click anywhere on the first line folds and unfolds the calls.
final class ToolsView: FlippedView, PagedPart {
    var toggle: () -> Void = {}
    private let pages: PageSet?

    init(_ box: ToolsBox, width: CGFloat) {
        pages = box.lines.map { PageSet($0, at: NSPoint(x: ToolsBox.indent, y: ToolsBox.header + ToolsBox.gap)) }
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: box.height))
        let symbol = NSImage(systemSymbolName: box.isOpen ? "chevron.down" : "chevron.right", accessibilityDescription: nil) ?? NSImage()
        let chevron = NSImageView(image: symbol.withSymbolConfiguration(.init(pointSize: 9, weight: .bold)) ?? symbol)
        chevron.contentTintColor = .labelColor
        chevron.frame = NSRect(x: 0, y: 0, width: 9, height: ToolsBox.header)
        addSubview(chevron)
        var leading = ToolsBox.indent
        for name in box.symbols {
            let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
            let icon = NSImageView(image: image.withSymbolConfiguration(.init(pointSize: 10, weight: .medium)) ?? image)
            icon.contentTintColor = .secondaryLabelColor
            icon.frame = NSRect(x: leading, y: 0, width: 13, height: ToolsBox.header)
            addSubview(icon)
            leading += 16
        }
        if !box.symbols.isEmpty { leading += 2 }
        let label = NSTextField(labelWithString: box.title)
        label.font = NSFont.preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.sizeToFit()
        let inset = label.cell?.titleRect(forBounds: label.bounds).minX ?? 0
        label.frame = NSRect(
            x: leading - inset, y: ((ToolsBox.header - label.frame.height) / 2).rounded(),
            width: min(label.frame.width, width - leading), height: label.frame.height,
        )
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.disclosureTriangle)
        setAccessibilityLabel(box.title)
        setAccessibilityValue(box.isOpen ? "expanded" : "collapsed")
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>) {
        pages?.reveal(shown, keeping: kept, in: self)
    }

    override func mouseDown(with event: NSEvent) {
        if convert(event.locationInWindow, from: nil).y <= ToolsBox.header { toggle() } else { super.mouseDown(with: event) }
    }

    /// The label and the chevron are part of the line, so a click on either is the line's.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is ReplyTextView || hit == nil ? hit : self
    }

    override func accessibilityPerformPress() -> Bool {
        toggle()
        return true
    }
}
