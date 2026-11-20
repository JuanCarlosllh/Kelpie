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

/// The user's message: its text in a bubble that hugs it, at the row's trailing edge.
@MainActor
final class BubbleBox {
    static let padding = NSSize(width: 12, height: 8)
    /// The room a bubble leaves at the leading edge, so the two sides of the conversation tell apart.
    static let lead: CGFloat = 60

    let text: TextStack
    let frame: NSRect
    let spoken: String
    private var shown: BubbleView?

    init(_ message: String, width: CGFloat) {
        let attributed = NSAttributedString(string: message, attributes: [.font: ReplyStyle.body, .foregroundColor: NSColor.white])
        text = TextStack(attributed, wrappingAt: max(40, width - Self.lead - 2 * Self.padding.width))
        let size = NSSize(width: text.usedWidth.rounded(.up) + 2 * Self.padding.width, height: text.size.height + 2 * Self.padding.height)
        frame = NSRect(x: width - size.width, y: 0, width: size.width, height: size.height)
        spoken = "You: \(message)"
    }

    func view() -> BubbleView {
        if let shown { return shown }
        let view = BubbleView(self)
        shown = view
        return view
    }
}

/// The accent colour behind the user's text, with the corner that points at the user less round than the others.
final class BubbleView: FlippedView, PagedPart {
    private let shape = CAShapeLayer()
    private let pages: PageSet

    init(_ box: BubbleBox) {
        pages = PageSet(box.text, at: NSPoint(x: BubbleBox.padding.width, y: BubbleBox.padding.height)) { page in
            page.selectedTextAttributes = [.backgroundColor: NSColor.white.withAlphaComponent(0.35), .foregroundColor: NSColor.white]
        }
        super.init(frame: box.frame)
        wantsLayer = true
        shape.path = Self.outline(bounds, radius: 12, pointed: 4)
        layer?.addSublayer(shape)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(box.spoken)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    var delegate: NSTextViewDelegate? {
        get { pages.delegate }
        set { pages.delegate = newValue }
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        shape.fillColor = NSColor.controlAccentColor.cgColor
    }

    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>) {
        pages.reveal(shown, keeping: kept, in: self)
    }

    /// The view is flipped, so the largest y is the bottom, where the pointed corner sits at the trailing side.
    private static func outline(_ rect: NSRect, radius: CGFloat, pointed: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: pointed)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}

/// The tools run between two replies: one line that says how many, which unfolds to a line per call.
@MainActor
final class ToolsBox {
    static let header: CGFloat = 16
    static let indent: CGFloat = 12
    static let gap: CGFloat = 4

    let title: String
    let isOpen: Bool
    /// Nil while the row is folded.
    let lines: TextStack?
    let height: CGFloat
    private var shown: ToolsView?

    init(_ calls: [ToolCall], isOpen: Bool, width: CGFloat) {
        title = Self.summary(of: calls)
        self.isOpen = isOpen
        if isOpen {
            let style = ReplyStyle.paragraph(spacing: 3) {
                $0.lineSpacing = 0
                $0.lineBreakMode = .byTruncatingMiddle
            }
            let text = NSMutableAttributedString(
                string: calls.map(\.label).joined(separator: "\n"),
                attributes: [.font: ReplyStyle.caption, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style],
            )
            let lines = TextStack(text, wrappingAt: max(40, width - Self.indent))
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
        let label = NSTextField(labelWithString: box.title)
        label.font = NSFont.preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.sizeToFit()
        let inset = label.cell?.titleRect(forBounds: label.bounds).minX ?? 0
        label.frame = NSRect(
            x: ToolsBox.indent - inset, y: ((ToolsBox.header - label.frame.height) / 2).rounded(),
            width: min(label.frame.width, width - ToolsBox.indent), height: label.frame.height,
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
