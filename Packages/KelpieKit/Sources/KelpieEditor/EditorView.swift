import AppKit

/// A plain-text editor on TextKit 1. Colours are temporary attributes, so they reach the screen but never the text, undo or a save.
@MainActor
public final class EditorView: NSScrollView {
    static let highlightLimit = 2 << 20
    static let longLine = 10000
    private static let unbounded = CGFloat(Float.greatestFiniteMagnitude)

    public let textView: NSTextView = EditorTextView(usingTextLayoutManager: false)
    public private(set) var isEdited = false
    public var onChange: (() -> Void)?
    public private(set) var path: String
    private(set) var lines: LineStarts
    private var saved: NSString
    private var worker: HighlightWorker?
    private var edits: [TextEdit] = []
    private var isColouring = false
    private var needsColours = false
    private var colouring: Task<Void, Never>?
    private var needsWrap = false
    private(set) var wrapsLines = false
    private let undo = UndoManager()

    public init(file: TextFile) {
        path = file.path
        saved = NSString(string: file.text)
        lines = LineStarts(file.text)
        super.init(frame: .zero)
        configure()
        textView.string = file.text
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.delegate = self
        textView.textStorage?.delegate = self
        colourOrWrap(file)
        verticalRulerView = LineNumberRuler(textView: textView, scrollView: self)
        hasVerticalRuler = true
        rulersVisible = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: contentView)
        requestColours()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    public var text: String {
        textView.string
    }

    func dragHost(for types: [NSPasteboard.PasteboardType]) -> NSView? {
        var view = superview
        while let candidate = view, Set(candidate.registeredDraggedTypes).isDisjoint(with: types) {
            view = candidate.superview
        }
        return view
    }

    public func save() throws(TextFileError) {
        let text = textView.string
        try TextFile.write(text, to: path)
        saved = NSString(string: text)
        updateEdited()
    }

    /// Replaces the text with what is on disk, keeping the selection and the scroll position where the new text allows.
    public func reload(_ file: TextFile) {
        let selection = textView.selectedRange()
        let origin = contentView.bounds.origin
        saved = NSString(string: file.text)
        textView.string = file.text
        lines = LineStarts(file.text)
        colourOrWrap(file)
        let length = (file.text as NSString).length
        let location = min(selection.location, length)
        textView.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
        contentView.scroll(to: origin)
        reflectScrolledClipView(contentView)
        undo.removeAllActions()
        textChanged()
    }

    override public func tile() {
        super.tile()
        requestColours()
    }

    @objc private func scrolled(_: Notification) {
        requestColours()
        verticalRulerView?.needsDisplay = true
    }

    /// Tests wait here until the colours of the current text are on screen.
    func coloursSettled() async {
        while let task = colouring {
            await task.value
            if task == colouring { return }
        }
    }

    /// A minified file is one line of megabytes, and colouring or laying it out on every keystroke froze the app, so such a file stays plain and wrapped.
    private func colourOrWrap(_ file: TextFile) {
        dropColouring()
        let length = (file.text as NSString).length
        if wrapsLines || lines.longestLine(length: length) > Self.longLine {
            wrapLines()
        } else if length <= Self.highlightLimit, let grammar = Grammar.id(forPath: file.path, text: file.text) {
            worker = HighlightWorker(grammar: grammar)
        }
    }

    /// A result still on its way belongs to the dropped worker, and `received` ignores it.
    private func dropColouring() {
        worker = nil
        edits = []
        isColouring = false
        needsColours = false
    }

    private func wrapLines() {
        dropColouring()
        needsWrap = false
        guard !wrapsLines else { return }
        wrapsLines = true
        let all = NSRange(location: 0, length: (textView.string as NSString).length)
        textView.layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
        hasHorizontalScroller = false
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.setFrameSize(NSSize(width: contentSize.width, height: textView.frame.height))
    }

    private func configure() {
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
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
        textView.layoutManager?.allowsNonContiguousLayout = true
        documentView = textView
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
    }

    /// The lines on screen and one screen above and below, so a scroll rarely shows text before its colours arrive.
    private var colourRange: NSRange {
        guard let layout = textView.layoutManager, let container = textView.textContainer else { return NSRange(location: 0, length: 0) }
        let visible = textView.visibleRect
        let glyphs = layout.glyphRange(forBoundingRect: visible.insetBy(dx: 0, dy: -visible.height), in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return (textView.string as NSString).lineRange(for: characters)
    }

    /// One request at a time, so the worker gets the edits in order, and those typed meanwhile go together in the next one.
    private func requestColours() {
        guard let worker else { return }
        guard !isColouring else {
            needsColours = true
            return
        }
        isColouring = true
        needsColours = false
        let batch = edits
        edits = []
        let text = textView.string
        let range = colourRange
        colouring = Task { [weak self] in
            let highlights = await worker.update(batch, text: text, colouring: range)
            self?.received(highlights, in: range, from: worker)
        }
    }

    /// Colours computed for a text that has changed since are dropped, and the next request brings the right ones.
    private func received(_ highlights: [Highlight], in range: NSRange, from source: HighlightWorker) {
        guard source === worker else { return }
        isColouring = false
        if edits.isEmpty { paint(highlights, in: range) }
        if !edits.isEmpty || needsColours { requestColours() }
    }

    private func paint(_ highlights: [Highlight], in range: NSRange) {
        guard let layout = textView.layoutManager else { return }
        let range = NSIntersectionRange(range, NSRange(location: 0, length: (textView.string as NSString).length))
        guard range.length > 0 else { return }
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        for highlight in highlights {
            let clipped = NSIntersectionRange(highlight.range, range)
            guard clipped.length > 0 else { continue }
            layout.addTemporaryAttribute(.foregroundColor, value: EditorPalette.color(for: highlight.kind), forCharacterRange: clipped)
        }
    }

    /// Lines away from the screen are coloured when they scroll in, so an edit recolours only around what is on screen.
    private func textChanged() {
        if needsWrap { wrapLines() }
        requestColours()
        (verticalRulerView as? LineNumberRuler)?.updateThickness()
        verticalRulerView?.needsDisplay = true
        updateEdited()
    }

    /// A literal comparison, so undoing back to the saved text clears the mark and a change of normalisation does not.
    private func updateEdited() {
        let current = textView.string as NSString
        let edited = current.length != saved.length || !current.isEqual(saved)
        guard edited != isEdited else { return }
        isEdited = edited
        onChange?()
    }
}

extension EditorView: NSTextViewDelegate {
    public func textDidChange(_: Notification) {
        textChanged()
    }

    public func undoManager(for _: NSTextView) -> UndoManager? {
        undo
    }
}

extension EditorView: @preconcurrency NSTextStorageDelegate {
    public func textStorage(
        _ storage: NSTextStorage,
        didProcessEditing mask: NSTextStorageEditActions,
        range: NSRange,
        changeInLength delta: Int,
    ) {
        guard mask.contains(.editedCharacters) else { return }
        let replaced = NSRange(location: range.location, length: range.length - delta)
        lines.replace(replaced, with: (storage.string as NSString).substring(with: range))
        if lines.longestLine(touching: range, length: storage.length) > Self.longLine { needsWrap = true }
        guard worker != nil, !needsWrap else { return }
        edits.append(TextEdit(range: replaced, inserted: (storage.string as NSString).substring(with: range)))
    }
}
