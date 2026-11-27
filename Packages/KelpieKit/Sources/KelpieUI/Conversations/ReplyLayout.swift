import AppKit
import KelpieCore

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
    /// How tall the first line is with the spacing below it, where a table's header row ends.
    let firstLineHeight: CGFloat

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
        firstLineHeight = manager.numberOfGlyphs > 0 ? manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height : 0
    }

    /// How far down the first `count` lines reach, or the whole height when the text has fewer.
    nonisolated func height(ofLines count: Int) -> CGFloat {
        var seen = 0
        for page in pages {
            var bottom: CGFloat?
            manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: page.container)) { _, used, _, _, stop in
                seen += 1
                if seen == count {
                    bottom = used.maxY
                    stop.pointee = true
                }
            }
            if let bottom { return (page.top + bottom).rounded(.up) }
        }
        return size.height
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
    /// A code block longer than this many lines folds, and shows the first `foldedLines` of them until it opens.
    nonisolated static let foldsAfter = 30
    nonisolated static let foldedLines = 20
    nonisolated static let footer: CGFloat = 24

    struct Fold: Sendable {
        let lines: Int
        let isOpen: Bool
    }

    let copied: String
    let height: CGFloat
    /// How far a table's tinted header row reaches from the box's top. Nil for code.
    let headerBand: CGFloat?
    /// Nil for a table and for code short enough to show whole.
    let fold: Fold?
    /// How much of the text shows, with its padding: all of it, or the first lines of folded code.
    let visibleHeight: CGFloat
    /// Which segment of its reply the box is, which names its fold among the reply's.
    let segment: Int
    private var shown: ReplyBoxView?

    nonisolated init(_ text: NSAttributedString, title: String?, isOpen: Bool = false, segment: Int = 0) {
        let stack = TextStack(text, wrappingAt: nil)
        self.title = title
        self.text = stack
        self.segment = segment
        copied = text.string
        let lines = title == nil ? 0 : copied.split(separator: "\n", omittingEmptySubsequences: false).count
        let fold = lines > Self.foldsAfter ? Fold(lines: lines, isOpen: isOpen) : nil
        self.fold = fold
        let textHeight = fold.map { $0.isOpen ? stack.size.height : stack.height(ofLines: Self.foldedLines) } ?? stack.size.height
        visibleHeight = textHeight + 2 * ReplyStyle.boxPadding
        height = (title == nil ? 0 : ReplyStyle.boxHeader + 1) + visibleHeight + (fold == nil ? 0 : Self.footer)
        headerBand = title == nil ? (ReplyStyle.boxPadding + stack.firstLineHeight).rounded() : nil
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
        case callout(CalloutBox)
    }

    struct Placed: Sendable {
        let part: Part
        let top: CGFloat
        let height: CGFloat
    }

    let width: CGFloat
    let height: CGFloat
    let parts: [Placed]

    /// `unfolded` holds the segments of long code that the user opened.
    nonisolated init(_ segments: [ReplySegment], width: CGFloat, unfolded: Set<Int> = []) {
        var parts: [Placed] = []
        var bottom: CGFloat = 0
        for (index, segment) in segments.enumerated() {
            let top = parts.isEmpty ? 0 : bottom + ReplyStyle.blockSpacing
            switch segment {
            case let .text(text):
                let stack = TextStack(text, wrappingAt: width)
                parts += stack.pages.map { Placed(part: .page(stack, $0), top: top + $0.top, height: $0.height) }
                bottom = top + stack.size.height
            case let .code(language, code):
                let box = ReplyBox(code, title: language ?? "code", isOpen: unfolded.contains(index), segment: index)
                parts.append(Placed(part: .box(box), top: top, height: box.height))
                bottom = top + box.height
            case let .table(table):
                let box = ReplyBox(table, title: nil)
                parts.append(Placed(part: .box(box), top: top, height: box.height))
                bottom = top + box.height
            case let .callout(kind, text):
                let box = CalloutBox(text, kind: kind, width: width)
                parts.append(Placed(part: .callout(box), top: top, height: box.height))
                bottom = top + box.height
            }
        }
        self.width = width
        self.parts = parts
        height = bottom
    }

    nonisolated init(_ part: Part, height: CGFloat, width: CGFloat) {
        self.width = width
        self.height = height
        parts = [Placed(part: part, top: 0, height: height)]
    }

    nonisolated static let headerGap: CGFloat = 4

    /// The body's parts below a header line, which a row that opens the agent's turn starts with.
    nonisolated init(header: NSAttributedString, above body: ReplyLayout) {
        let stack = TextStack(header, wrappingAt: body.width)
        let shift = stack.size.height + Self.headerGap
        parts = stack.pages.map { Placed(part: .page(stack, $0), top: $0.top, height: $0.height) }
            + body.parts.map { Placed(part: $0.part, top: $0.top + shift, height: $0.height) }
        width = body.width
        height = body.height + shift
    }

    /// Such as "Claude Code · 10:42", the name in the weight of a label.
    nonisolated static func turnHeader(speaker: String, date: Date?) -> NSAttributedString {
        let font = NSFont.preferredFont(forTextStyle: .caption1)
        let header = NSMutableAttributedString(string: speaker, attributes: [
            .font: NSFont.systemFont(ofSize: font.pointSize, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor,
        ])
        if let date {
            let time = date.formatted(date: .omitted, time: .shortened)
            header.append(NSAttributedString(string: " · \(time)", attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        return header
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
    func layout(of entry: ConversationEntry, width: CGFloat, context: ReplyContext, isOpen: Bool, unfolded: Set<Int> = []) -> ReplyLayout {
        clock += 1
        if let known = layouts[entry.id], known.width == width { return known }
        pending[entry.id] = nil
        var layout: ReplyLayout
        switch entry.item {
        case let .user(text, _):
            let message = MessageImages.split(text).text
            let card = MessageCard(segments(of: entry, context: context), spoken: message, width: width, isOpen: isOpen, unfolded: unfolded)
            layout = ReplyLayout(.message(card), height: card.frame.height, width: width)
        case let .tools(calls):
            let tools = ToolsBox(calls, isOpen: isOpen, width: width)
            layout = ReplyLayout(.tools(tools), height: tools.height, width: width)
        default:
            layout = ReplyLayout(segments(of: entry, context: context), width: width, unfolded: unfolded)
        }
        if entry.opensTurn { layout = ReplyLayout(header: ReplyLayout.turnHeader(speaker: context.speaker, date: entry.item.date), above: layout) }
        layouts[entry.id] = layout
        return layout
    }

    func links(of id: String) -> Set<ReplyContext.LinkKey> {
        links[id] ?? []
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
    func prepare(_ entry: ConversationEntry, width: CGFloat, context: ReplyContext, isOpen: Bool = false, unfolded: Set<Int> = []) {
        let id = entry.id
        guard pending[id] == nil, !hasLayout(of: id, width: width) else { return }
        clock += 1
        let request = clock
        pending[id] = request
        let known = texts[id]?.segments
        let blocks = Self.blocks(of: entry)
        let message: String? = if case let .user(text, _) = entry.item { MessageImages.split(text).text } else { nil }
        let header = entry.opensTurn ? ReplyLayout.turnHeader(speaker: context.speaker, date: entry.item.date) : nil
        queue.addOperation { [weak self] in
            let inline = ReplyInline(context: context)
            let segments = known ?? ReplyComposer(inline: inline).segments(of: blocks)
            let body: ReplyLayout
            if let message {
                let card = MessageCard(segments, spoken: message, width: width, isOpen: isOpen, unfolded: unfolded)
                body = ReplyLayout(.message(card), height: card.frame.height, width: width)
            } else {
                body = ReplyLayout(segments, width: width, unfolded: unfolded)
            }
            let layout = header.map { ReplyLayout(header: $0, above: body) } ?? body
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
