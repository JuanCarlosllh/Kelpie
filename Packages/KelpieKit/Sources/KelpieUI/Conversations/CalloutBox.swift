import AppKit
import KelpieCore

/// A GitHub alert in a reply: its text wrapped in a box of its kind's colour, with a bar down its leading edge.
@MainActor
final class CalloutBox {
    nonisolated static let padding = NSSize(width: 12, height: 9)
    nonisolated static let bar: CGFloat = 3

    let kind: CalloutKind
    let text: TextStack
    let height: CGFloat
    private var shown: CalloutView?

    nonisolated init(_ text: NSAttributedString, kind: CalloutKind, width: CGFloat) {
        let stack = TextStack(text, wrappingAt: max(40, width - Self.bar - 2 * Self.padding.width))
        self.kind = kind
        self.text = stack
        height = stack.size.height + 2 * Self.padding.height
    }

    func view(width: CGFloat) -> CalloutView {
        if let shown, shown.frame.width == width { return shown }
        let view = CalloutView(self, width: width)
        shown = view
        return view
    }
}

/// The fill and the bar are the layers' own, so a tall callout draws nothing.
final class CalloutView: FlippedView, PagedPart {
    private let box: CalloutBox
    private let pages: PageSet
    private let bar = CALayer()

    init(_ box: CalloutBox, width: CGFloat) {
        self.box = box
        pages = PageSet(box.text, at: NSPoint(x: CalloutBox.bar + CalloutBox.padding.width, y: CalloutBox.padding.height))
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: box.height))
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        bar.frame = NSRect(x: 0, y: 0, width: CalloutBox.bar, height: box.height)
        layer?.addSublayer(bar)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(box.kind.title)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    var pageDelegate: NSTextViewDelegate? {
        get { pages.delegate }
        set { pages.delegate = newValue }
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        layer?.backgroundColor = ReplyStyle.calloutFill(box.kind.tint).cgColor
        bar.backgroundColor = ReplyStyle.ink(box.kind.tint).cgColor
    }

    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>) {
        pages.reveal(shown, keeping: kept, in: self)
    }
}
