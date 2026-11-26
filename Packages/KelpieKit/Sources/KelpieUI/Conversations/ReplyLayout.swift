import AppKit
import KelpieCore

/// Draws what an attribute cannot: the bar beside a quote, a rule's line, and the pills behind chips and inline code.
final class ReplyLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, glyphsToShow.length > 0 else { return }
        var page = NSRange()
        guard let container = textContainer(forGlyphAt: glyphsToShow.location, effectiveRange: &page) else { return }
        let shown = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let whole = NSRange(location: 0, length: storage.length)
        var drawn = shown.location
        while drawn < NSMaxRange(shown) {
            var quote = NSRange()
            if storage.attribute(.replyQuote, at: drawn, longestEffectiveRange: &quote, in: whole) != nil {
                let glyphs = NSIntersectionRange(glyphRange(forCharacterRange: quote, actualCharacterRange: nil), page)
                let lines = boundingRect(forGlyphRange: glyphs, in: container)
                ReplyStyle.quoteBar.setFill()
                NSRect(x: origin.x, y: origin.y + lines.minY, width: 3, height: lines.height).fill()
            }
            drawn = max(NSMaxRange(quote), drawn + 1)
        }
        let canvas = PageCanvas(container: container, glyphs: page, origin: origin)
        storage.enumerateAttribute(.replyChip, in: shown) { value, range, _ in
            guard let chip = value as? ReplyChip else { return }
            fillPills(range, chip.fill, outset: 0, on: canvas)
        }
        storage.enumerateAttribute(.replyCode, in: shown) { value, range, _ in
            guard value != nil else { return }
            fillPills(range, ReplyStyle.inlineCodeFill, outset: ReplyStyle.codeOutset, on: canvas)
        }
        let width = container.size.width < 100_000 ? container.size.width : usedRect(for: container).width
        storage.enumerateAttribute(.replyRule, in: shown) { value, range, _ in
            guard value != nil else { return }
            let line = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            NSColor.separatorColor.setFill()
            NSRect(x: origin.x, y: origin.y + (line.midY - 0.5).rounded(), width: width, height: 1).fill()
        }
    }
}

/// The page a layout manager draws into: its container, the glyphs it holds and where it sits in its view.
private struct PageCanvas {
    let container: NSTextContainer
    let glyphs: NSRange
    let origin: NSPoint
}

private extension ReplyLayoutManager {
    /// One rounded pill per line the span covers, as tall as its font rather than its line, so line spacing never stretches it.
    func fillPills(_ characters: NSRange, _ fill: NSColor, outset: CGFloat, on canvas: PageCanvas) {
        let glyphs = NSIntersectionRange(glyphRange(forCharacterRange: characters, actualCharacterRange: nil), canvas.glyphs)
        guard glyphs.length > 0, let storage = textStorage else { return }
        fill.setFill()
        var index = glyphs.location
        while index < NSMaxRange(glyphs) {
            var line = NSRange()
            let fragment = lineFragmentRect(forGlyphAt: index, effectiveRange: &line)
            let piece = NSIntersectionRange(line, glyphs)
            guard piece.length > 0 else { break }
            let span = boundingRect(forGlyphRange: piece, in: canvas.container)
            let font = storage.attribute(.font, at: characterIndexForGlyph(at: piece.location), effectiveRange: nil) as? NSFont ?? ReplyStyle.body
            let baseline = fragment.minY + location(forGlyphAt: piece.location).y
            let pill = NSRect(
                x: canvas.origin.x + span.minX - outset, y: canvas.origin.y + baseline - font.ascender - 1,
                width: span.width + 2 * outset, height: font.ascender - font.descender + 2,
            )
            NSBezierPath(roundedRect: pill, xRadius: ReplyStyle.pillRadius, yRadius: ReplyStyle.pillRadius).fill()
            index = NSMaxRange(piece)
        }
    }
}

/// A text laid out once at a width, in pages one below the other. A page is a view small enough to draw whole in one frame,
/// and the pages share a layout manager, so a selection runs across them.
/// It is laid out on any thread, and only the main actor makes its views.
@MainActor
final class TextStack {
    struct Page: @unchecked Sendable {
        fileprivate let container: NSTextContainer
        let top: CGFloat
        let height: CGFloat
    }

    nonisolated static let pageHeight: CGFloat = 480

    private nonisolated(unsafe) let storage: NSTextStorage
    private nonisolated(unsafe) let manager: ReplyLayoutManager
    let pages: [Page]
    let size: NSSize
    /// How wide the longest line is, which wrapped text needs to hug it.
    let usedWidth: CGFloat

    /// A nil width never wraps, as code and tables do.
    nonisolated init(_ text: NSAttributedString, wrappingAt width: CGFloat?) {
        let storage = NSTextStorage(attributedString: text)
        let manager = ReplyLayoutManager()
        storage.addLayoutManager(manager)
        var pages: [Page] = []
        var bottom: CGFloat = 0
        var widest: CGFloat = 0
        var laidOut = 0
        repeat {
            let container = NSTextContainer(size: NSSize(width: width ?? 10_000_000, height: Self.pageHeight))
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            let glyphs = manager.glyphRange(for: container)
            let used = manager.usedRect(for: container)
            pages.append(Page(container: container, top: bottom, height: used.height.rounded(.up)))
            bottom += used.height.rounded(.up)
            widest = max(widest, used.width)
            guard glyphs.length > 0 else { break }
            laidOut = NSMaxRange(glyphs)
        } while laidOut < manager.numberOfGlyphs
        self.storage = storage
        self.manager = manager
        self.pages = pages
        size = NSSize(width: width ?? widest.rounded(.up), height: bottom)
        usedWidth = widest
    }

    /// The container keeps its text view, so showing the layout again brings the same view back.
    func view(of page: Page) -> ReplyTextView {
        if let view = page.container.textView as? ReplyTextView { return view }
        let view = ReplyTextView(frame: NSRect(x: 0, y: page.top, width: size.width, height: page.height), textContainer: page.container)
        view.textContainerInset = .zero
        view.wantsLayer = true
        view.layer?.drawsAsynchronously = true
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.autoresizingMask = []
        view.isAutomaticLinkDetectionEnabled = false
        view.linkTextAttributes = [.foregroundColor: NSColor.controlAccentColor, .cursor: NSCursor.pointingHand]
        return view
    }
}

/// A code block or a table: a box as wide as the reply whose text never wraps.
@MainActor
final class ReplyBox {
    /// Nil for a table. A code block without a language reads "code".
    let title: String?
    let text: TextStack
    let copied: String
    let height: CGFloat
    private var shown: ReplyBoxView?

    nonisolated init(_ text: NSAttributedString, title: String?) {
        let stack = TextStack(text, wrappingAt: nil)
        self.title = title
        self.text = stack
        copied = text.string
        height = (title == nil ? 0 : ReplyStyle.boxHeader + 1) + stack.size.height + 2 * ReplyStyle.boxPadding
    }

    func view(width: CGFloat) -> ReplyBoxView {
        if let shown, shown.frame.width == width { return shown }
        let view = ReplyBoxView(box: self, width: width)
        shown = view
        return view
    }
}

/// A row measured at one width. A reply is the pages of its texts and its boxes from top to bottom, 8 points between two blocks.
@MainActor
final class ReplyLayout {
    enum Part: Sendable {
        case page(TextStack, TextStack.Page)
        case box(ReplyBox)
        case message(MessageCard)
        case tools(ToolsBox)
    }

    struct Placed: Sendable {
        let part: Part
        let top: CGFloat
        let height: CGFloat
    }

    let width: CGFloat
    let height: CGFloat
    let parts: [Placed]

    nonisolated init(_ segments: [ReplySegment], width: CGFloat) {
        var parts: [Placed] = []
        var bottom: CGFloat = 0
        for segment in segments {
            let top = parts.isEmpty ? 0 : bottom + ReplyStyle.blockSpacing
            switch segment {
            case let .text(text):
                let stack = TextStack(text, wrappingAt: width)
                parts += stack.pages.map { Placed(part: .page(stack, $0), top: top + $0.top, height: $0.height) }
                bottom = top + stack.size.height
            case let .code(language, code):
                let box = ReplyBox(code, title: language ?? "code")
                parts.append(Placed(part: .box(box), top: top, height: box.height))
                bottom = top + box.height
            case let .table(table):
                let box = ReplyBox(table, title: nil)
                parts.append(Placed(part: .box(box), top: top, height: box.height))
                bottom = top + box.height
            }
        }
        self.width = width
        self.parts = parts
        height = bottom
    }

    init(_ part: Part, height: CGFloat, width: CGFloat) {
        self.width = width
        self.height = height
        parts = [Placed(part: part, top: 0, height: height)]
    }
}

/// The attributed text of each reply, and the layout at the list's width of the rows near the screen that AppKit draws.
/// A reply is composed and laid out on a background queue ahead of the screen. One the screen needs sooner is made at once.
@MainActor
final class ReplyLayouts {
    private static let textLimit = 1024

    /// Tells the list a reply's height, and learns whether the reply is close enough to the screen to keep its layout.
    var prepared: (_ id: String, _ height: CGFloat) -> Bool = { _, _ in false }
    private var texts: [String: (segments: [ReplySegment], used: Int)] = [:]
    /// The links each composed reply holds. It outlives the reply's text, so a height measured with old data is measured again.
    private var links: [String: Set<ReplyContext.LinkKey>] = [:]
    /// The list says which to keep, because only it knows which rows are near the screen.
    private var layouts: [String: ReplyLayout] = [:]
    /// The request each reply waits on. A result of an earlier request for it is dropped.
    private var pending: [String: Int] = [:]
    private var clock = 0
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
        return queue
    }()

    /// `isOpen` says whether a row that folds shows what it holds.
    func layout(of entry: ConversationEntry, width: CGFloat, context: ReplyContext, isOpen: Bool) -> ReplyLayout {
        clock += 1
        if let known = layouts[entry.id], known.width == width { return known }
        pending[entry.id] = nil
        let layout: ReplyLayout
        switch entry.item {
        case let .user(text, _):
            let message = MessageImages.split(text).text
            let card = MessageCard(segments(of: entry, context: context), spoken: message, width: width)
            layout = ReplyLayout(.message(card), height: card.frame.height, width: width)
        case let .tools(calls):
            let tools = ToolsBox(calls, isOpen: isOpen, width: width)
            layout = ReplyLayout(.tools(tools), height: tools.height, width: width)
        default:
            layout = ReplyLayout(segments(of: entry, context: context), width: width)
        }
        layouts[entry.id] = layout
        return layout
    }

    func hasLayout(of id: String, width: CGFloat) -> Bool {
        layouts[id]?.width == width
    }

    var layoutCount: Int {
        layouts.count
    }

    func keepLayouts(of ids: Set<String>) {
        layouts = layouts.filter { ids.contains($0.key) }
    }

    /// Composes and lays out a reply off the main thread, then hands its height to `prepared`.
    func prepare(_ entry: ConversationEntry, width: CGFloat, context: ReplyContext) {
        let id = entry.id
        guard pending[id] == nil, !hasLayout(of: id, width: width) else { return }
        clock += 1
        let request = clock
        pending[id] = request
        let known = texts[id]?.segments
        let blocks = entry.blocks
        queue.addOperation { [weak self] in
            let inline = ReplyInline(context: context)
            let segments = known ?? ReplyComposer(inline: inline).segments(of: blocks)
            let layout = ReplyLayout(segments, width: width)
            let links = known == nil ? inline.links : nil
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { self?.adopt(layout, segments, links: links, of: id, request: request) }
            }
        }
    }

    private func adopt(_ layout: ReplyLayout, _ segments: [ReplySegment], links: Set<ReplyContext.LinkKey>?, of id: String, request: Int) {
        guard pending[id] == request else { return }
        pending[id] = nil
        keep(segments, of: id)
        if let links { record(links, of: id) }
        if prepared(id, layout.height) { layouts[id] = layout }
    }

    private func segments(of entry: ConversationEntry, context: ReplyContext) -> [ReplySegment] {
        if let known = texts[entry.id] {
            texts[entry.id]?.used = clock
            return known.segments
        }
        let inline = ReplyInline(context: context)
        let segments = ReplyComposer(inline: inline).segments(of: Self.blocks(of: entry))
        keep(segments, of: entry.id)
        record(inline.links, of: entry.id)
        return segments
    }

    /// A reply's blocks come parsed with its entry. A message is split here, since only its fenced code is markdown.
    private static func blocks(of entry: ConversationEntry) -> [MarkdownBlock] {
        guard case let .user(text, _) = entry.item else { return entry.blocks }
        return MarkdownBlocks.message(MessageImages.split(text).text)
    }

    private func record(_ used: Set<ReplyContext.LinkKey>, of id: String) {
        links[id] = used.isEmpty ? nil : used
    }

    private func keep(_ segments: [ReplySegment], of id: String) {
        texts[id] = (segments, clock)
        guard texts.count > Self.textLimit else { return }
        let cutoff = texts.values.map(\.used).sorted().dropLast(Self.textLimit / 2).last ?? 0
        texts = texts.filter { $0.value.used > cutoff }
    }

    func forget(_ id: String) {
        texts[id] = nil
        layouts[id] = nil
        pending[id] = nil
        links[id] = nil
    }

    /// Forgets the replies whose chips read differently with `new`, and answers their ids, or nil when that is every reply.
    /// A request still on the queue was composed with `old`, so it is dropped and asked again.
    func forgetChanges(from old: ReplyContext, to new: ReplyContext) -> Set<String>? {
        guard let changed = new.changedLinks(from: old) else {
            forgetAll()
            return nil
        }
        guard !changed.isEmpty else { return [] }
        pending = [:]
        let ids = Set(links.filter { !$0.value.isDisjoint(with: changed) }.keys)
        ids.forEach(forget)
        return ids
    }

    /// The workers changed, so every chip may read differently.
    func forgetAll() {
        texts = [:]
        links = [:]
        forgetLayouts()
    }

    /// The width changed, so the texts stay and wrap again.
    func forgetLayouts() {
        layouts = [:]
        pending = [:]
        queue.cancelAllOperations()
    }
}
