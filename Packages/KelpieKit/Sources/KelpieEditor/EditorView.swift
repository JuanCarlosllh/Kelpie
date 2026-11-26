import AppKit
import KelpieCore

/// A plain-text editor on TextKit 1. Colours are temporary attributes, so they reach the screen but never the text, undo or a save.
@MainActor
public final class EditorView: NSScrollView, DragHosting {
    nonisolated static let highlightLimit = 2 << 20
    nonisolated static let longLine = 10000
    private static let unbounded = CGFloat(Float.greatestFiniteMagnitude)

    public let textView: NSTextView = EditorTextView(usingTextLayoutManager: false)
    public private(set) var isEdited = false
    public var onChange: (() -> Void)?
    public var onTextChange: (() -> Void)?
    /// What the branch changed in this file, drawn in the gutter.
    public var changeMarks: [LineMark] = [] {
        didSet { verticalRulerView?.needsDisplay = true }
    }

    public private(set) var path: String
    public private(set) var style = EditorStyle()
    private(set) var lines: LineStarts
    private var saved: NSString
    private var worker: HighlightWorker?
    private var edits: [TextEdit] = []
    private(set) var isColouring = false
    private var needsColours = false
    /// What the last paint coloured, so a scroll inside it asks for nothing.
    private var coloured: NSRange?
    private var colouring: Task<Void, Never>?
    private var needsPlain = false
    private(set) var isPlain = false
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
        colourUnlessLong(file)
        verticalRulerView = LineNumberRuler(textView: textView, scrollView: self)
        hasVerticalRuler = true
        rulersVisible = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: contentView)
        restyle(relayout: true)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    public var text: String {
        textView.string
    }

    /// Through the text view, so the line starts, the colours and one undo step see the cleanup.
    private func cleanUp() {
        let edits = TextCleanup.edits(
            in: textView.string as NSString, trimming: style.settings.trimsWhitespace, finalNewline: style.settings.addsFinalNewline,
        )
        let ascending = edits.reversed()
        guard let storage = textView.textStorage, !edits.isEmpty else { return }
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        guard textView.shouldChangeText(inRanges: ascending.map { NSValue(range: $0.range) }, replacementStrings: ascending.map(\.inserted)) else { return }
        storage.beginEditing()
        for edit in edits {
            storage.replaceCharacters(in: edit.range, with: edit.inserted)
        }
        storage.endEditing()
        textView.didChangeText()
    }

    /// A change of metrics lays the text out again from the line at the top. Colours alone only repaint.
    public func apply(_ style: EditorStyle) {
        let top = topCharacter
        let relayout = style.relayouts(from: self.style)
        self.style = style
        restyle(relayout: relayout)
        if relayout { scroll(toCharacter: top) }
    }

    /// Non-contiguous layout knows a line's place only once the text above it is laid out.
    func scroll(toCharacter index: Int) {
        guard let layout = textView.layoutManager, index > 0, index < (textView.string as NSString).length else { return }
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: index + 1))
        let line = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: index), effectiveRange: nil)
        let target = NSRect(origin: NSPoint(x: contentView.bounds.minX, y: line.minY + textView.textContainerOrigin.y), size: contentView.bounds.size)
        contentView.scroll(to: contentView.constrainBoundsRect(target).origin)
        reflectScrolledClipView(contentView)
    }

    private var topCharacter: Int {
        guard let layout = textView.layoutManager, let container = textView.textContainer, !textView.string.isEmpty else { return 0 }
        let point = NSPoint(x: 0, y: textView.visibleRect.minY - textView.textContainerOrigin.y + 1)
        return layout.characterIndexForGlyph(at: layout.glyphIndex(for: point, in: container))
    }

    /// Attributes go straight to the storage, so a change of style is neither an edit nor an undo step.
    private func restyle(relayout: Bool) {
        wrap(textView, style.settings.wrapsLines || isPlain)
        let colours = style.colours
        var attributes = style.attributes
        attributes[.foregroundColor] = colours.foreground
        textView.typingAttributes = attributes
        textView.defaultParagraphStyle = style.paragraph
        if let storage = textView.textStorage {
            let all = NSRange(location: 0, length: storage.length)
            if relayout {
                storage.setAttributes(attributes, range: all)
            } else {
                storage.addAttribute(.foregroundColor, value: colours.foreground, range: all)
            }
        }
        (textView as? EditorTextView)?.style = style
        textView.backgroundColor = colours.background
        backgroundColor = colours.background
        textView.insertionPointColor = colours.cursor
        textView.selectedTextAttributes = [.backgroundColor: colours.selection]
        (verticalRulerView as? LineNumberRuler)?.updateThickness()
        tile()
        verticalRulerView?.needsDisplay = true
        requestColours()
    }

    public func save() throws(TextFileError) {
        cleanUp()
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
        colourUnlessLong(file)
        let length = (file.text as NSString).length
        let location = min(selection.location, length)
        textView.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
        contentView.scroll(to: origin)
        reflectScrolledClipView(contentView)
        undo.removeAllActions()
        textChanged()
    }

    /// Without wrapping, a text narrower than the tab still fills it, so the current line and the background reach the edge.
    override public func tile() {
        super.tile()
        textView.minSize = NSSize(width: contentSize.width, height: textView.minSize.height)
        colourWhatScrolledIn()
    }

    @objc private func scrolled(_: Notification) {
        colourWhatScrolledIn()
        verticalRulerView?.needsDisplay = true
    }

    /// Tests wait here until the colours of the current text are on screen.
    func coloursSettled() async {
        while let task = colouring {
            await task.value
            if task == colouring { return }
        }
    }

    /// A minified file is one line of megabytes, and colouring it on every keystroke froze the app, so such a file stays plain.
    private func colourUnlessLong(_ file: TextFile) {
        dropColouring()
        let length = (file.text as NSString).length
        if isPlain || lines.longestLine(length: length) > Self.longLine {
            turnPlain()
        } else if length <= Self.highlightLimit, let grammar = Grammar.id(forPath: file.path, text: file.text) {
            worker = HighlightWorker(grammar: grammar)
        }
    }

    /// A result still on its way belongs to the dropped worker, and `received` ignores it.
    private func dropColouring() {
        worker = nil
        coloured = nil
        edits = []
        isColouring = false
        needsColours = false
    }

    private func turnPlain() {
        dropColouring()
        needsPlain = false
        guard !isPlain else { return }
        isPlain = true
        wrap(textView, true)
        let all = NSRange(location: 0, length: (textView.string as NSString).length)
        textView.layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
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
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.autoresizingMask = [.width, .height]
        textView.textContainer?.containerSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.textContainer?.widthTracksTextView = true
        textView.layoutManager?.allowsNonContiguousLayout = true
        documentView = textView
        hasVerticalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
    }

    /// The lines on screen and one screen above and below, so a scroll rarely shows text before its colours arrive.
    private var colourRange: NSRange {
        (textView.string as NSString).lineRange(for: characters(within: 1))
    }

    /// The characters on screen and `screens` of a screen above and below.
    private func characters(within screens: CGFloat) -> NSRange {
        guard let layout = textView.layoutManager, let container = textView.textContainer else { return NSRange(location: 0, length: 0) }
        let visible = textView.visibleRect
        let glyphs = layout.glyphRange(forBoundingRect: visible.insetBy(dx: 0, dy: -visible.height * screens), in: container)
        return layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
    }

    /// Each paint redraws its whole range, so a scroll asks again only once it comes within half a screen of uncoloured text.
    private func colourWhatScrolledIn() {
        guard worker != nil else { return }
        let near = characters(within: 0.5)
        if let coloured, edits.isEmpty, coloured.location <= near.location, NSMaxRange(near) <= NSMaxRange(coloured) { return }
        requestColours()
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

    /// Lines away from the screen are coloured when they scroll in, so an edit recolours only around what is on screen.
    private func textChanged() {
        if needsPlain { turnPlain() }
        coloured = nil
        requestColours()
        (verticalRulerView as? LineNumberRuler)?.updateThickness()
        verticalRulerView?.needsDisplay = true
        updateEdited()
        onTextChange?()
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
        if lines.longestLine(touching: range, length: storage.length) > Self.longLine { needsPlain = true }
        guard worker != nil, !needsPlain else { return }
        edits.append(TextEdit(range: replaced, inserted: (storage.string as NSString).substring(with: range)))
    }
}

private extension EditorView {
    func paint(_ highlights: [Highlight], in range: NSRange) {
        guard let text = textView as? EditorTextView else { return }
        let range = NSIntersectionRange(range, NSRange(location: 0, length: (textView.string as NSString).length))
        guard range.length > 0 else { return }
        let interval = Log.signposts.beginInterval("editor colours")
        defer { Log.signposts.endInterval("editor colours", interval) }
        coloured = range
        text.paintColours(over: range) { layout in
            layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
            for highlight in highlights {
                let clipped = NSIntersectionRange(highlight.range, range)
                guard clipped.length > 0 else { continue }
                layout.addTemporaryAttribute(.foregroundColor, value: style.colours.color(for: highlight.kind), forCharacterRange: clipped)
            }
        }
    }
}
