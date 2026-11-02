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
    private var highlighter: Highlighter?
    private var pending: [NSRange] = []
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
        highlighter = nil
        colourOrWrap(file)
        pending = [NSRange(location: 0, length: (file.text as NSString).length)]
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
        recolour(visibleRange)
    }

    @objc private func scrolled(_: Notification) {
        recolour(visibleRange)
        verticalRulerView?.needsDisplay = true
    }

    /// A minified file is one line of megabytes, and colouring or laying it out on every keystroke froze the app, so such a file stays plain and wrapped.
    private func colourOrWrap(_ file: TextFile) {
        if wrapsLines || lines.longestLine(length: (file.text as NSString).length) > Self.longLine {
            wrapLines()
        } else {
            highlighter = Self.highlighter(for: file)
        }
    }

    private func wrapLines() {
        highlighter = nil
        pending = []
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

    private static func highlighter(for file: TextFile) -> Highlighter? {
        guard (file.text as NSString).length <= highlightLimit, let grammar = Grammar(path: file.path) else { return nil }
        return Highlighter(grammar: grammar, text: file.text)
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

    private var visibleRange: NSRange {
        guard let layout = textView.layoutManager, let container = textView.textContainer else { return NSRange(location: 0, length: 0) }
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return (textView.string as NSString).lineRange(for: characters)
    }

    private func recolour(_ range: NSRange) {
        guard let layout = textView.layoutManager else { return }
        let range = NSIntersectionRange(range, NSRange(location: 0, length: (textView.string as NSString).length))
        guard range.length > 0 else { return }
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        for highlight in highlighter?.highlights(in: range) ?? [] {
            let clipped = NSIntersectionRange(highlight.range, range)
            guard clipped.length > 0 else { continue }
            layout.addTemporaryAttribute(.foregroundColor, value: EditorPalette.color(for: highlight.kind), forCharacterRange: clipped)
        }
    }

    /// Ranges outside the viewport are coloured when they scroll in, so an edit recolours only what is on screen.
    private func textChanged() {
        if needsWrap { wrapLines() }
        let visible = visibleRange
        for range in pending {
            recolour(NSIntersectionRange(range, visible))
        }
        pending = []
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
        if lines.longestLine(touching: range, length: storage.length) > Self.longLine {
            highlighter = nil
            needsWrap = true
        }
        pending += highlighter?.edit(replacing: replaced, with: range.length, in: storage.string) ?? []
    }
}
