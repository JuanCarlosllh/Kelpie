import AppKit
import KelpieCore

/// A read-only diff on TextKit 1, coloured as the editor colours. Colours are temporary attributes, so a copy gives plain code.
@MainActor
public final class DiffView: NSScrollView, DragHosting {
    private static let unbounded = CGFloat(Float.greatestFiniteMagnitude)

    public let textView: NSTextView
    private let rowsView: DiffTextView
    private let path: String
    private(set) var document = DiffDocument(hunks: [])
    private var colouring: Task<Void, Never>?

    public init(diff: FileDiff, path: String) {
        rowsView = DiffTextView(usingTextLayoutManager: false)
        textView = rowsView
        self.path = path
        super.init(frame: .zero)
        configure()
        verticalRulerView = DiffRuler(textView: textView, scrollView: self)
        hasVerticalRuler = true
        rulersVisible = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: contentView)
        show(diff)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    /// The row at the top of the screen.
    var firstVisibleRow: DiffRow? {
        guard let layout = textView.layoutManager, let container = textView.textContainer, !document.rows.isEmpty else { return nil }
        let top = NSPoint(x: 0, y: textView.visibleRect.minY - textView.textContainerOrigin.y + 1)
        let glyph = layout.glyphIndex(for: top, in: container)
        return document.rows[document.row(at: layout.characterIndexForGlyph(at: glyph))]
    }

    /// Keeps the line at the top of the screen at the top, wherever the new diff has it.
    public func show(_ diff: FileDiff) {
        let anchor = firstVisibleRow
        if case let .hunks(hunks) = diff.body {
            document = DiffDocument(hunks: hunks)
        } else {
            document = DiffDocument(hunks: [])
        }
        textView.string = document.text
        rowsView.document = document
        (verticalRulerView as? DiffRuler)?.document = document
        if let anchor, let index = row(matching: anchor) { scroll(toRow: index) }
        colour(diff)
    }

    /// Lines past a short line still need its row's background, so the text is never narrower than the screen.
    override public func tile() {
        super.tile()
        textView.minSize = NSSize(width: contentSize.width, height: contentSize.height)
    }

    /// Tests wait here until the colours of the current diff are on screen.
    func coloursSettled() async {
        await colouring?.value
    }

    @objc private func scrolled(_: Notification) {
        verticalRulerView?.needsDisplay = true
    }

    /// The old side of an uncommitted or branch diff stays put while the agent edits, so its number anchors first.
    private func row(matching anchor: DiffRow) -> Int? {
        if let old = anchor.oldNumber, let index = document.rows.firstIndex(where: { $0.oldNumber == old }) { return index }
        guard let new = anchor.newNumber else { return nil }
        return document.rows.firstIndex { $0.newNumber == new }
    }

    private func scroll(toRow index: Int) {
        guard let layout = textView.layoutManager else { return }
        let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: document.starts[index]), effectiveRange: nil)
        contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: fragment.minY + textView.textContainerOrigin.y))
        reflectScrolledClipView(contentView)
    }

    private func colour(_ diff: FileDiff) {
        colouring?.cancel()
        colouring = nil
        let oldText = diff.oldText
        let newText = diff.newText
        let size = max(oldText?.utf16.count ?? 0, newText?.utf16.count ?? 0)
        guard size <= EditorView.highlightLimit, let grammar = Grammar.id(forPath: path, text: newText ?? oldText ?? "") else { return }
        let document = document
        colouring = Task { [weak self] in
            let highlights = await Task.detached {
                guard let loaded = Grammar(id: grammar) else { return [Highlight]() }
                let old = oldText.map { Highlighter(grammar: loaded, text: $0).highlights(in: NSRange(location: 0, length: ($0 as NSString).length)) }
                let new = newText.map { Highlighter(grammar: loaded, text: $0).highlights(in: NSRange(location: 0, length: ($0 as NSString).length)) }
                return DiffColours.highlights(for: document, old: old ?? [], oldText: oldText, new: new ?? [], newText: newText)
            }.value
            guard let self, !Task.isCancelled, self.document == document, let layout = textView.layoutManager else { return }
            for highlight in highlights {
                layout.addTemporaryAttribute(.foregroundColor, value: EditorPalette.color(for: highlight.kind), forCharacterRange: highlight.range)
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
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.autoresizingMask = [.width, .height]
        textView.textContainer?.containerSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.textContainer?.widthTracksTextView = false
        documentView = textView
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
    }
}

/// Paints each added, removed and header row across the whole width, behind the text and the selection.
final class DiffTextView: EditorTextView {
    var document: DiffDocument? {
        didSet { needsDisplay = true }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let document, !document.rows.isEmpty, let layout = layoutManager, let container = textContainer else { return }
        let glyphs = layout.glyphRange(forBoundingRect: rect.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y), in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var index = document.row(at: characters.location)
        while index < document.rows.count, document.starts[index] <= NSMaxRange(characters) {
            if let colour = DiffPalette.background(document.rows[index].kind) {
                let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: document.starts[index]), effectiveRange: nil)
                colour.setFill()
                NSRect(x: bounds.minX, y: fragment.minY + textContainerOrigin.y, width: bounds.width, height: fragment.height)
                    .intersection(rect)
                    .fill(using: .sourceOver)
            }
            index += 1
        }
    }
}
