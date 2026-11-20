import AppKit
import KelpieCore

/// A read-only markdown document on TextKit 1, in a column of limited width centred in the pane.
/// Code colours are temporary attributes, as in the editor, so a copy gives plain text.
@MainActor
public final class MarkdownView: NSScrollView, DragHosting, NSTextViewDelegate {
    private static let unbounded = CGFloat(Float.greatestFiniteMagnitude)

    /// Where the screen stood: the heading at its top and how far below it, else the bare position.
    private struct Anchor {
        let heading: String?
        let offset: Double
        let top: Double
    }

    private struct Fence {
        let grammar: String
        let start: Int
        let source: String
    }

    public let textView: NSTextView
    private var rendering: MarkdownRendering?
    private var colouring: Task<Void, Never>?

    public private(set) var topHeading: String?
    public var onTopHeadingChange: ((String?) -> Void)?
    public var onLink: ((URL) -> Void)?
    /// The text wraps again, so the heading at the top keeps its place, as on a reload.
    public var width = MarkdownWidth.medium {
        didSet {
            guard width != oldValue else { return }
            let anchor = anchor()
            tile()
            restore(anchor)
            updateTopHeading()
        }
    }

    public init() {
        textView = EditorTextView(usingTextLayoutManager: false)
        textView.textContainer?.replaceLayoutManager(MarkdownLayoutManager())
        super.init(frame: .zero)
        configure()
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override public func tile() {
        super.tile()
        let side = max(MarkdownStyle.margin, (contentSize.width - MarkdownStyle.column(width)) / 2)
        guard textView.textContainerInset.width != side else { return }
        textView.textContainerInset = NSSize(width: side, height: MarkdownStyle.margin)
    }

    /// A reader at the top stays there. Otherwise the heading at the top keeps its distance, or the screen its place.
    public func show(_ rendering: MarkdownRendering) {
        let anchor = anchor()
        colouring?.cancel()
        self.rendering = rendering
        textView.textStorage?.setAttributedString(rendering.text)
        restore(anchor)
        updateTopHeading()
        colour()
    }

    /// An unknown heading, or none, opens at the top.
    public func scroll(toHeading anchor: String?) {
        if let anchor, rendering?.headings.contains(where: { $0.anchor == anchor }) == true {
            scroll(toY: y(ofHeading: anchor))
        } else {
            scroll(toY: 0)
        }
        updateTopHeading()
    }

    public func end() {
        colouring?.cancel()
    }

    public func textView(_: NSTextView, clickedOnLink link: Any, at _: Int) -> Bool {
        guard let url = link as? URL else { return false }
        onLink?(url)
        return true
    }

    /// Tests wait here until the code of the current document is coloured.
    func coloursSettled() async {
        await colouring?.value
    }

    func y(ofHeading anchor: String) -> Double {
        guard let heading = rendering?.headings.first(where: { $0.anchor == anchor }), let layout = textView.layoutManager else { return 0 }
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: heading.range.location + 1))
        let glyph = layout.glyphIndexForCharacter(at: heading.range.location)
        return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + textView.textContainerOrigin.y
    }

    @objc private func scrolled(_: Notification) {
        updateTopHeading()
    }

    private var top: Double {
        contentView.bounds.minY
    }

    private func anchor() -> Anchor? {
        guard rendering != nil, top > 0 else { return nil }
        let heading = headingAtTop()
        return Anchor(heading: heading, offset: heading.map { top - y(ofHeading: $0) } ?? 0, top: top)
    }

    private func restore(_ anchor: Anchor?) {
        guard let anchor else { return scroll(toY: 0) }
        if let heading = anchor.heading, rendering?.headings.contains(where: { $0.anchor == heading }) == true {
            scroll(toY: y(ofHeading: heading) + anchor.offset)
        } else {
            scroll(toY: anchor.top)
        }
    }

    /// Layout runs lazily, so a line's place is known only once the text above it is laid out, and the clip view does not clamp.
    private func scroll(toY target: Double) {
        guard target > 0, let layout = textView.layoutManager, let container = textView.textContainer else {
            contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: 0))
            reflectScrolledClipView(contentView)
            return
        }
        layout.ensureLayout(for: container)
        let bottom = layout.usedRect(for: container).maxY + textView.textContainerOrigin.y + textView.textContainerInset.height
        contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: min(target, max(0, bottom - contentView.bounds.height))))
        reflectScrolledClipView(contentView)
    }

    private func headingAtTop() -> String? {
        guard let rendering, !rendering.headings.isEmpty, let layout = textView.layoutManager, let container = textView.textContainer else { return nil }
        let point = NSPoint(x: 0, y: textView.visibleRect.minY - textView.textContainerOrigin.y + 1)
        let character = layout.characterIndexForGlyph(at: layout.glyphIndex(for: point, in: container))
        return rendering.headings.last { $0.range.location <= character }?.anchor
    }

    private func updateTopHeading() {
        let heading = headingAtTop()
        guard heading != topHeading else { return }
        topHeading = heading
        onTopHeadingChange?(heading)
    }

    /// Fences in a known language colour from the top down, within the editor's budget. A very long line leaves its fence plain.
    private func colour() {
        guard let rendering else { return }
        let text = rendering.text.string as NSString
        var budget = EditorView.highlightLimit
        let fences = rendering.code.compactMap { code -> Fence? in
            guard let language = code.language, let grammar = Grammar.id(forFence: language), code.range.length <= budget else { return nil }
            let source = text.substring(with: code.range)
            guard !source.split(separator: "\n").contains(where: { $0.utf16.count > EditorView.longLine }) else { return nil }
            budget -= code.range.length
            return Fence(grammar: grammar, start: code.range.location, source: source)
        }
        colouring = Task { [weak self] in
            for fence in fences {
                let highlights = await Self.highlights(of: fence.source, grammar: fence.grammar)
                guard !Task.isCancelled, let self else { return }
                paint(highlights, from: fence.start)
            }
        }
    }

    private nonisolated static func highlights(of source: String, grammar: String) async -> [Highlight] {
        await Task.detached {
            guard let loaded = Grammar(id: grammar) else { return [] }
            return Highlighter(grammar: loaded, text: source).highlights(in: NSRange(location: 0, length: (source as NSString).length))
        }.value
    }

    private func paint(_ highlights: [Highlight], from start: Int) {
        guard let layout = textView.layoutManager as? MarkdownLayoutManager, let lower = highlights.map(\.range.location).min(),
              let upper = highlights.map({ NSMaxRange($0.range) }).max()
        else { return }
        layout.paintColours(over: NSRange(location: start + lower, length: upper - lower)) {
            for highlight in highlights {
                let range = NSRange(location: highlight.range.location + start, length: highlight.range.length)
                layout.addTemporaryAttribute(.foregroundColor, value: EditorPalette.color(for: highlight.kind), forCharacterRange: range)
            }
        }
    }

    private func configure() {
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(width: MarkdownStyle.margin, height: MarkdownStyle.margin)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.autoresizingMask = [.width, .height]
        textView.textContainer?.containerSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.textContainer?.widthTracksTextView = true
        // Non-contiguous layout lost the height of text blocks and tables when the column moved, and no later layout repaired it.
        textView.layoutManager?.allowsNonContiguousLayout = false
        textView.delegate = self
        documentView = textView
        hasVerticalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
    }
}
