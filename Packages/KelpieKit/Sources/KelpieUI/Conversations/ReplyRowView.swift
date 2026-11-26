import AppKit
import KelpieCore

/// What a reply's views ask of the list that shows them.
@MainActor
protocol ReplyRowHost: AnyObject {
    func showWorker(_ terminal: TerminalID)
    func toggleRow(_ id: String)
    /// Only one text holds a selection, as in a single text view.
    func selectionBegan(in view: ReplyTextView)
    /// The details of an issue that a chip's card shows, or nil when Jira cannot answer.
    func jiraDetails(of key: JiraIssueKey) async -> IssueDetails?
}

/// A drag that starts on the conversation selects text or does nothing. It never moves the window.
class FlippedView: NSView {
    override var isFlipped: Bool {
        true
    }

    override var mouseDownCanMoveWindow: Bool {
        false
    }
}

/// A row that AppKit draws: a reply, the user's message or a line of tools.
/// It holds the views of the parts near the screen only, so a long reply never draws at once.
final class ReplyRowView: FlippedView {
    weak var host: ReplyRowHost?
    private(set) var layout: ReplyLayout?
    private var id = ""
    private var copied: String?
    private var date: Date?
    private var attached: [Int: NSView] = [:]
    private var hoverBar: HoverBar?
    /// False for the row inside a message card, whose own row shows the bar.
    var showsHoverBar = true

    /// `copied` is what Copy Message copies: a reply's markdown, so lists and code survive a paste. Nil offers no copy.
    func show(_ layout: ReplyLayout, id: String, copied: String?, date: Date? = nil) {
        self.id = id
        self.copied = copied
        self.date = date
        let offersCopy = copied != nil && showsHoverBar
        if offersCopy != isAccessibilityElement() {
            setAccessibilityElement(offersCopy)
            setAccessibilityRole(offersCopy ? .group : nil)
            setAccessibilityLabel(offersCopy ? "Message" : nil)
            setAccessibilityCustomActions(offersCopy ? [NSAccessibilityCustomAction(name: "Copy", target: self, selector: #selector(copyAction))] : [])
        }
        guard layout !== self.layout else { return }
        clear()
        self.layout = layout
    }

    func clear() {
        layout = nil
        attached.values.forEach { $0.removeFromSuperview() }
        attached = [:]
        hoverBar?.removeFromSuperview()
        hoverBar = nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if showsHoverBar, !trackingAreas.contains(where: { $0.owner === self }) {
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        }
    }

    override func mouseEntered(with _: NSEvent) {
        guard showsHoverBar, copied != nil, hoverBar == nil else { return }
        let bar = HoverBar(time: date?.formatted(date: .omitted, time: .shortened)) { [weak self] in self?.copyMessage() }
        bar.setFrameOrigin(NSPoint(x: bounds.maxX - bar.frame.width, y: 0))
        addSubview(bar)
        hoverBar = bar
    }

    override func mouseExited(with _: NSEvent) {
        hoverBar?.removeFromSuperview()
        hoverBar = nil
    }

    /// Adds the parts that reach into `shown` and takes away those outside `kept`, both measured from the row's top.
    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>) {
        guard let layout else { return }
        for (index, part) in layout.parts.enumerated() {
            let span = part.top ... part.top + part.height
            if span.overlaps(shown), attached[index] == nil {
                attached[index] = attach(part.part, top: part.top, width: layout.width)
            } else if !span.overlaps(kept), let view = attached.removeValue(forKey: index) {
                view.removeFromSuperview()
            }
            if let paged = attached[index] as? PagedPart {
                paged.reveal(
                    (shown.lowerBound - part.top) ... (shown.upperBound - part.top),
                    keeping: (kept.lowerBound - part.top) ... (kept.upperBound - part.top),
                )
            }
        }
    }

    private func attach(_ part: ReplyLayout.Part, top: CGFloat, width: CGFloat) -> NSView {
        let view: NSView
        var leading: CGFloat = 0
        switch part {
        case let .page(stack, page):
            let text = stack.view(of: page)
            text.delegate = self
            view = text
        case let .box(box):
            let boxView = box.view(width: width)
            boxView.pageDelegate = self
            boxView.toggleFold = { [weak self] in
                guard let self else { return }
                host?.toggleRow("\(id)#\(box.segment)")
            }
            view = boxView
        case let .message(card):
            let cardView = card.view()
            cardView.content.host = host
            cardView.content.show(card.content, id: id, copied: copied)
            cardView.toggleFold = { [weak self] in
                guard let self else { return }
                host?.toggleRow(id)
            }
            leading = card.frame.minX
            view = cardView
        case let .tools(tools):
            let toolsView = tools.view(width: width)
            toolsView.toggle = { [weak self] in
                guard let self else { return }
                host?.toggleRow(id)
            }
            view = toolsView
        case let .callout(box):
            let calloutView = box.view(width: width)
            calloutView.pageDelegate = self
            view = calloutView
        }
        view.setFrameOrigin(NSPoint(x: leading, y: top))
        addSubview(view)
        return view
    }

    override func menu(for _: NSEvent) -> NSMenu? {
        guard copied != nil else { return nil }
        let menu = NSMenu()
        menu.addItem(copyMessageItem())
        return menu
    }

    private func copyMessageItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Copy Message", action: #selector(copyMessage), keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func copyMessage() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copied ?? "", forType: .string)
    }

    @objc private func copyAction() -> Bool {
        copyMessage()
        return true
    }
}

extension ReplyRowView: NSTextViewDelegate {
    func textView(_: NSTextView, clickedOnLink link: Any, at _: Int) -> Bool {
        guard let url = link as? URL ?? (link as? String).flatMap(URL.init(string:)), let terminal = ReplyInline.worker(in: url) else { return false }
        host?.showWorker(terminal)
        return true
    }

    func textView(_: NSTextView, menu: NSMenu, for _: NSEvent, at _: Int) -> NSMenu? {
        guard copied != nil else { return menu }
        menu.insertItem(copyMessageItem(), at: 0)
        menu.insertItem(.separator(), at: 1)
        return menu
    }
}

/// A page of a reply's text. It selects and copies, follows links and never edits.
final class ReplyTextView: NSTextView {
    /// AppKit draws a view only where it shows, a strip per scrolled frame. A page is small, so it draws whole, once.
    /// Text that scrolls sideways can be very wide, so it still draws only the columns its box shows.
    override var visibleRect: NSRect {
        guard let clip = superview?.superview as? NSClipView, clip.superview is SidewaysScrollView else { return bounds }
        let columns = convert(clip.bounds, from: clip)
        return NSRect(x: columns.minX, y: 0, width: columns.width, height: bounds.height).intersection(bounds)
    }

    /// The row this page belongs to. A page inside a message card answers to the card's own row.
    var row: ReplyRowView? {
        var view = superview
        while let current = view, !(current is ReplyRowView) { view = current.superview }
        return view as? ReplyRowView
    }

    override func becomeFirstResponder() -> Bool {
        row?.host?.selectionBegan(in: self)
        return super.becomeFirstResponder()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if !trackingAreas.contains(where: { $0.owner === self && $0.options.contains(.mouseMoved) }) {
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        }
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        ChipCards.shared.pointer(at: chipCard(at: convert(event.locationInWindow, from: nil)), in: self)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        ChipCards.shared.pointer(at: nil, in: self)
    }

    override func mouseDown(with event: NSEvent) {
        ChipCards.shared.close()
        super.mouseDown(with: event)
    }

    /// The card of the chip under the point, and where the chip is, in this page's coordinates.
    private func chipCard(at point: NSPoint) -> (card: ReplyCard, rect: NSRect)? {
        guard let layout = layoutManager, let container = textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let inner = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: inner, in: container)
        guard layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(inner) else { return nil }
        var range = NSRange()
        let index = layout.characterIndexForGlyph(at: glyph)
        guard index < storage.length, let card = (storage.attribute(.replyChip, at: index, effectiveRange: &range) as? ReplyChip)?.card else { return nil }
        let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        return (card, layout.boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y))
    }

    override func resignFirstResponder() -> Bool {
        setSelectedRange(NSRange(location: 0, length: 0))
        return super.resignFirstResponder()
    }
}

/// A scroll view that scrolls only sideways and hands a vertical scroll to the conversation around it.
final class SidewaysScrollView: NSScrollView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    /// A page draws only the columns its box shows and AppKit then takes it for drawn, so the columns that scroll in would stay empty.
    @objc private func scrolled() {
        documentView?.subviews.forEach { $0.setNeedsDisplay($0.visibleRect) }
    }

    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
            super.scrollWheel(with: event)
        } else {
            nextResponder?.scrollWheel(with: event)
        }
    }
}

/// The box of a code block or a table. Text wider than the box scrolls sideways, and code gets its language and a copy button on top.
/// Its fill and border are the layer's own, so a tall box draws nothing.
final class ReplyBoxView: FlippedView, PagedPart {
    private let box: ReplyBox
    private let content = FlippedView()
    private let pages: PageSet
    private let top: CGFloat
    private var copyButton: NSButton?
    private let band = CALayer()
    var toggleFold: () -> Void = {}

    init(box: ReplyBox, width: CGFloat) {
        self.box = box
        top = (box.title == nil ? 0 : ReplyStyle.boxHeader + 1)
        pages = PageSet(box.text, at: NSPoint(x: ReplyStyle.boxPadding, y: ReplyStyle.boxPadding))
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: box.height))
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        if let header = box.headerBand {
            layer?.masksToBounds = true
            band.frame = NSRect(x: 0, y: 0, width: width, height: header)
            layer?.addSublayer(band)
        }
        let inset = 2 * ReplyStyle.boxPadding
        content.frame = NSRect(x: 0, y: top, width: box.text.size.width + inset, height: box.text.size.height + inset)
        if content.frame.width <= width, box.fold?.isOpen != false {
            addSubview(content)
        } else {
            let scroll = SidewaysScrollView(frame: NSRect(x: 0, y: top, width: width, height: box.visibleHeight))
            if box.fold?.isOpen == false {
                scroll.wantsLayer = true
                scroll.layer?.mask = FoldFade.mask(for: NSRect(x: 0, y: 0, width: width, height: box.visibleHeight))
            }
            scroll.drawsBackground = false
            scroll.hasHorizontalScroller = true
            scroll.scrollerStyle = .overlay
            scroll.autohidesScrollers = true
            scroll.verticalScrollElasticity = .none
            scroll.documentView = content
            addSubview(scroll)
        }
        if let title = box.title { addHeader(title) }
        if let fold = box.fold {
            let title = fold.isOpen ? "Show fewer lines" : "Show all \(fold.lines) lines"
            let button = FoldFade.button(title, target: self, action: #selector(foldCode))
            button.setFrameOrigin(NSPoint(x: ReplyStyle.boxPadding - 2, y: top + box.visibleHeight + 1))
            addSubview(button)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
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
        layer?.backgroundColor = (box.title == nil ? ReplyStyle.tableBoxFill : ReplyStyle.codeBoxFill).cgColor
        layer?.borderColor = ReplyStyle.boxBorder.cgColor
        band.backgroundColor = ReplyStyle.tableHeaderFill.cgColor
    }

    func reveal(_ shown: ClosedRange<CGFloat>, keeping kept: ClosedRange<CGFloat>) {
        pages.reveal((shown.lowerBound - top) ... (shown.upperBound - top), keeping: (kept.lowerBound - top) ... (kept.upperBound - top), in: content)
    }

    private func addHeader(_ title: String) {
        let label = NSTextField(labelWithString: title)
        label.font = ReplyStyle.caption
        label.textColor = .secondaryLabelColor
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: ReplyStyle.boxPadding, y: ((ReplyStyle.boxHeader - label.frame.height) / 2).rounded()))
        addSubview(label)
        let rule = NSBox(frame: NSRect(x: 0, y: ReplyStyle.boxHeader, width: bounds.width, height: 1))
        rule.boxType = .separator
        addSubview(rule)
        let button = NSButton(image: Self.symbol("doc.on.doc"), target: self, action: #selector(copyCode))
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = "Copy the code"
        button.setAccessibilityLabel("Copy")
        button.frame = NSRect(x: bounds.width - 30, y: 3, width: 22, height: ReplyStyle.boxHeader - 6)
        addSubview(button)
        copyButton = button
        setAccessibilityLabel(title == "code" ? "Code" : "\(title) code")
    }

    private static func symbol(_ name: String) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        return image.withSymbolConfiguration(.init(pointSize: 11, weight: .regular)) ?? image
    }

    @objc private func foldCode() {
        toggleFold()
    }

    @objc private func copyCode() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(box.copied, forType: .string)
        copyButton?.image = Self.symbol("checkmark")
        copyButton?.setAccessibilityLabel("Copied")
    }
}
