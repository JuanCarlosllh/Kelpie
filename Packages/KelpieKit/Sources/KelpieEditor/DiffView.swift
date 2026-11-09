import AppKit
import KelpieCore

/// A read-only review on TextKit 1, coloured as the editor colours. Colours are temporary attributes, so a copy gives plain code.
@MainActor
public final class DiffView: NSScrollView, DragHosting, NSTextViewDelegate {
    private static let unbounded = CGFloat(Float.greatestFiniteMagnitude)
    /// The header's height and gap at the 13 pt default, scaled with the font size.
    static let headerHeight = 30.0
    private static let headerGap = 18.0

    public let textView: NSTextView
    public private(set) var style = EditorStyle()
    private let rowsView: DiffTextView
    private(set) var document = DiffDocument(files: [], more: 0)
    private(set) var files: [FileDiff] = []
    private var colouring: Task<Void, Never>?
    /// Each file's colours from its file row, kept while the file stays the same.
    private var colours: [String: (file: FileDiff, highlights: [Highlight])] = [:]

    public private(set) var topFile: Int?
    public var onTopFileChange: ((Int?) -> Void)?
    public var onShowFile: ((Int) -> Void)?

    /// The reach of a split review, the larger of its sides, so each side scrolls sideways as far as the other.
    var sharedReach = 0.0 {
        didSet {
            guard sharedReach != oldValue else { return }
            tile()
            if textView.isHorizontallyResizable { textView.setFrameSize(NSSize(width: rowsView.minimumWidth, height: textView.frame.height)) }
        }
    }

    /// The old side of a split review scrolls with the new side, which alone shows a scroller.
    public init(side: DiffSide? = nil) {
        rowsView = DiffTextView(usingTextLayoutManager: false)
        textView = rowsView
        super.init(frame: .zero)
        configure()
        hasVerticalScroller = side != .old
        verticalRulerView = DiffRuler(textView: textView, scrollView: self)
        hasVerticalRuler = true
        rulersVisible = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    /// The row at the top of the screen.
    var firstVisibleRow: DiffRow? {
        firstVisibleIndex.map { document.rows[$0] }
    }

    /// An equal review changes nothing. Otherwise the top line, the selection and the colours of unchanged files stay.
    public func show(_ document: DiffDocument, files: [FileDiff]) {
        guard document != self.document || files != self.files else { return }
        let anchor = anchor
        load(document, files: files)
        scroll(toRow: anchor.flatMap(index(matching:)) ?? 0)
        updateTopFile()
        colour()
    }

    /// Takes the review without laying it out or colouring it, for a split review that lays out both sides once.
    func load(_ document: DiffDocument, files: [FileDiff]) {
        let selection = carriedSelection(to: document, files: files)
        self.document = document
        self.files = files
        textView.string = document.text
        wrapRows()
        styleRows()
        rowsView.document = document
        (verticalRulerView as? DiffRuler)?.document = document
        if let selection { textView.setSelectedRange(selection) }
    }

    /// A change of metrics lays the review out again at the same line. Colours alone only repaint.
    public func apply(_ style: EditorStyle) {
        let relayout = style.relayouts(from: self.style)
        let anchor = relayout ? anchor : nil
        restyle(style)
        if relayout { layOutInOrder() }
        if let anchor { scroll(to: anchor) }
    }

    /// Takes the style without laying out or moving, for a split review that does both once its sides agree.
    func restyle(_ style: EditorStyle) {
        self.style = style
        wrapRows()
        rowsView.style = style
        (verticalRulerView as? DiffRuler)?.style = style
        textView.backgroundColor = style.colours.background
        backgroundColor = style.colours.background
        textView.insertionPointColor = style.colours.cursor
        textView.selectedTextAttributes = [.backgroundColor: style.colours.selection]
        styleRows()
        for (index, file) in files.enumerated() {
            if let kept = colours[file.change.path], kept.file == file { paint(kept.highlights, from: start(of: index, in: document)) }
        }
        verticalRulerView?.needsDisplay = true
    }

    public func scroll(toFile index: Int) {
        guard document.fileRows.indices.contains(index) else { return }
        scroll(toRow: document.fileRows[index])
        updateTopFile()
    }

    /// Stops colouring. A file being coloured finishes off the main thread and is dropped.
    public func end() {
        colouring?.cancel()
    }

    public func textView(_: NSTextView, clickedOnLink link: Any, at _: Int) -> Bool {
        guard let index = link as? Int else { return false }
        onShowFile?(index)
        return true
    }

    /// Tests wait here until the colours of the current review are on screen.
    func coloursSettled() async {
        await colouring?.value
    }

    @objc private func scrolled(_: Notification) {
        verticalRulerView?.needsDisplay = true
        updateTopFile()
    }

    func updateTopFile() {
        let top = firstVisibleRow?.file
        guard top != topFile else { return }
        topFile = top
        onTopFileChange?(top)
    }

    /// A selection inside one file that did not change moves with that file.
    private func carriedSelection(to next: DiffDocument, files nextFiles: [FileDiff]) -> NSRange? {
        let range = textView.selectedRange()
        guard range.length > 0, !document.fileRows.isEmpty else { return nil }
        let file = document.file(at: range.location)
        guard document.file(at: NSMaxRange(range) - 1) == file,
              let moved = nextFiles.firstIndex(where: { $0.change.path == document.paths[file] }),
              files[file] == nextFiles[moved]
        else { return nil }
        return NSRange(location: range.location - start(of: file, in: document) + start(of: moved, in: next), length: range.length)
    }

    private func start(of file: Int, in document: DiffDocument) -> Int {
        document.starts[document.fileRows[file]]
    }

    /// Without wrapping, rows narrower than the screen still need their background to its edge.
    override public func tile() {
        super.tile()
        rowsView.minimumWidth = max(contentSize.width, textWidth + sharedReach)
        textView.minSize = NSSize(width: rowsView.minimumWidth, height: textView.minSize.height)
    }

    /// Code takes the style, file rows are headers and notes quiet. The link of a left-out file holds its index, never a URL.
    private func styleRows() {
        guard let storage = textView.textStorage else { return }
        let link = DiffDocument.showFile.utf16.count
        var code = style.attributes
        code[.foregroundColor] = style.colours.foreground
        textView.typingAttributes = code
        storage.beginEditing()
        storage.setAttributes(code, range: NSRange(location: 0, length: storage.length))
        for (index, row) in document.rows.enumerated() where row.kind == .file || row.kind == .note {
            let range = NSRange(location: document.starts[index], length: row.text.utf16.count)
            guard row.kind == .note else {
                styleHeader(row, at: range, first: index == 0, in: storage)
                continue
            }
            storage.addAttribute(.foregroundColor, value: style.colours.lineNumber, range: range)
            if files.indices.contains(row.file), files[row.file].body == .leftOut, row.text.hasSuffix(DiffDocument.showFile) {
                storage.addAttribute(.link, value: row.file, range: NSRange(location: NSMaxRange(range) - link, length: link))
            }
        }
        storage.endEditing()
    }

    /// Taller than a code line and after a gap, in the interface font, with the status letter and counts in colour.
    private func styleHeader(_ row: DiffRow, at range: NSRange, first: Bool, in storage: NSTextStorage) {
        let scale = style.settings.fontSize / 13
        let height = (Self.headerHeight * scale).rounded()
        let font = NSFont.systemFont(ofSize: style.settings.fontSize, weight: .semibold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = height
        paragraph.maximumLineHeight = height
        paragraph.paragraphSpacingBefore = first ? 0 : (Self.headerGap * scale).rounded()
        let lift = (height - font.ascender + font.descender) / 2
        let line = NSRange(location: range.location, length: range.length + 1)
        storage.addAttributes([.font: font, .paragraphStyle: paragraph, .baselineOffset: lift], range: line)
        guard files.indices.contains(row.file), !row.text.isEmpty else { return }
        let change = files[row.file].change
        storage.addAttribute(.foregroundColor, value: DiffPalette.status(change.status), range: NSRange(location: range.location, length: 1))
        guard let additions = change.additions, let deletions = change.deletions else { return }
        let added = "+\(additions)".utf16.count
        let removed = "−\(deletions)".utf16.count
        storage.addAttribute(.foregroundColor, value: style.colours.added, range: NSRange(location: NSMaxRange(range) - removed - 1 - added, length: added))
        storage.addAttribute(.foregroundColor, value: style.colours.removed, range: NSRange(location: NSMaxRange(range) - removed, length: removed))
    }

    /// Unchanged files paint their kept colours at once. The others colour one by one, from the file on screen down.
    func colour() {
        colouring?.cancel()
        let document = document
        let files = files
        var kept: [String: (file: FileDiff, highlights: [Highlight])] = [:]
        var queue: [Int] = []
        for (index, file) in files.enumerated() {
            guard case .hunks = file.body else { continue }
            if let cached = colours[file.change.path], cached.file == file {
                kept[file.change.path] = cached
                paint(cached.highlights, from: start(of: index, in: document))
            } else {
                queue.append(index)
            }
        }
        colours = kept
        let top = topFile ?? 0
        queue.sort { ($0 < top ? 1 : 0, $0) < ($1 < top ? 1 : 0, $1) }
        colouring = Task { [weak self] in
            for index in queue {
                guard !Task.isCancelled, let self else { return }
                let file = files[index]
                let size = max(file.oldText?.utf16.count ?? 0, file.newText?.utf16.count ?? 0)
                guard size <= EditorView.highlightLimit,
                      let grammar = Grammar.id(forPath: file.change.path, text: file.newText ?? file.oldText ?? "")
                else { continue }
                let highlights = await Self.highlights(of: file, at: index, in: document, grammar: grammar)
                guard !Task.isCancelled, self.document == document else { return }
                colours[file.change.path] = (file, highlights)
                paint(highlights, from: start(of: index, in: document))
            }
        }
    }

    /// Each side is highlighted whole off the main thread, then laid onto the file's rows, counted from its file row.
    private nonisolated static func highlights(of file: FileDiff, at index: Int, in document: DiffDocument, grammar: String) async -> [Highlight] {
        await Task.detached {
            guard let loaded = Grammar(id: grammar) else { return [] }
            let old = file.oldText.map { Highlighter(grammar: loaded, text: $0).highlights(in: NSRange(location: 0, length: ($0 as NSString).length)) }
            let new = file.newText.map { Highlighter(grammar: loaded, text: $0).highlights(in: NSRange(location: 0, length: ($0 as NSString).length)) }
            let start = document.starts[document.fileRows[index]]
            return DiffColours.highlights(
                for: document,
                file: index,
                old: DiffColours.ColouredText(highlights: old ?? [], text: file.oldText),
                new: DiffColours.ColouredText(highlights: new ?? [], text: file.newText),
            ).map { Highlight(range: NSRange(location: $0.range.location - start, length: $0.range.length), kind: $0.kind) }
        }.value
    }

    private func paint(_ highlights: [Highlight], from start: Int) {
        guard let lower = highlights.map(\.range.location).min(), let upper = highlights.map({ NSMaxRange($0.range) }).max() else { return }
        rowsView.paintColours(over: NSRange(location: start + lower, length: upper - lower)) { layout in
            for highlight in highlights {
                let range = NSRange(location: highlight.range.location + start, length: highlight.range.length)
                layout.addTemporaryAttribute(.foregroundColor, value: style.colours.color(for: highlight.kind), forCharacterRange: range)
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
        textView.font = style.font
        textView.textColor = style.colours.foreground
        textView.backgroundColor = style.colours.background
        backgroundColor = style.colours.background
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.autoresizingMask = [.width, .height]
        textView.textContainer?.containerSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        textView.textContainer?.widthTracksTextView = true
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.delegate = self
        documentView = textView
        hasVerticalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
    }
}

/// Paints each added, removed and hunk header row, and each file header, across the whole width, behind the text and the selection.
final class DiffTextView: EditorTextView {
    var minimumWidth = 0.0

    /// AppKit resets `minSize` and sizes the text down to its own lines whenever the clip view resizes, as legacy scrollers do on each tile.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(NSSize(width: isHorizontallyResizable ? max(newSize.width, minimumWidth) : newSize.width, height: newSize.height))
    }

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
            if document.rows[index].kind == .file {
                let used = layout.band(of: document.range(ofRow: index))
                style.diff.drawHeader(
                    in: NSRect(x: bounds.minX, y: used.minY + textContainerOrigin.y, width: bounds.width, height: used.height),
                    clippedTo: rect,
                )
            } else if let colour = style.diff.background(document.rows[index].kind) {
                let fragment = layout.fragments(of: document.range(ofRow: index))
                colour.setFill()
                NSRect(x: bounds.minX, y: fragment.minY + textContainerOrigin.y, width: bounds.width, height: fragment.height)
                    .intersection(rect)
                    .fill(using: .sourceOver)
            }
            if !document.rows[index].words.isEmpty, let colour = style.diff.word(document.rows[index].kind) {
                paintWords(of: index, in: document, colour: colour, clippedTo: rect)
            }
            index += 1
        }
    }

    /// A changed span is painted on every line fragment it takes, so a wrapped change stays marked.
    private func paintWords(of index: Int, in document: DiffDocument, colour: NSColor, clippedTo rect: NSRect) {
        guard let layout = layoutManager, let container = textContainer else { return }
        let origin = textContainerOrigin
        let unselected = NSRange(location: NSNotFound, length: 0)
        colour.setFill()
        for word in document.rows[index].words {
            let characters = NSRange(location: document.starts[index] + word.location, length: word.length)
            let glyphs = layout.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            layout.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: unselected, in: container) { enclosing, _ in
                enclosing.offsetBy(dx: origin.x, dy: origin.y).intersection(rect).fill(using: .sourceOver)
            }
        }
    }
}
