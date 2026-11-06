import AppKit
import KelpieCore

extension DiffView: ReviewSurface {
    public var anchor: DiffAnchor? {
        guard let index = firstVisibleIndex, document.paths.indices.contains(document.rows[index].file) else { return nil }
        let row = document.rows[index]
        return DiffAnchor(
            path: document.paths[row.file],
            oldNumber: row.oldNumber,
            newNumber: row.newNumber,
            later: Array(document.paths.dropFirst(row.file + 1)),
        )
    }

    public func show(_ documents: DiffDocuments, files: [FileDiff]) {
        show(documents.unified, files: files)
    }

    public func scroll(to anchor: DiffAnchor) {
        scroll(toRow: index(matching: anchor) ?? 0)
        updateTopFile()
    }

    /// The old side of a live review stays put while the agent edits, so its number anchors first. A file gone takes the next one.
    func index(matching anchor: DiffAnchor) -> Int? {
        guard let file = document.paths.firstIndex(of: anchor.path) else {
            return anchor.later.lazy.compactMap { self.document.paths.firstIndex(of: $0) }.first.map { document.fileRows[$0] }
        }
        let rows = document.fileRows[file] ..< (file + 1 < document.fileRows.count ? document.fileRows[file + 1] : document.rows.count)
        if let old = anchor.oldNumber, let index = rows.first(where: { document.rows[$0].oldNumber == old }) { return index }
        if let new = anchor.newNumber, let index = rows.first(where: { document.rows[$0].newNumber == new }) { return index }
        return document.fileRows[file]
    }

    var firstVisibleIndex: Int? {
        guard let layout = textView.layoutManager, let container = textView.textContainer, !document.rows.isEmpty else { return nil }
        let top = NSPoint(x: 0, y: textView.visibleRect.minY - textView.textContainerOrigin.y + 1)
        let glyph = layout.glyphIndex(for: top, in: container)
        return document.row(at: layout.characterIndexForGlyph(at: glyph))
    }

    /// After a change of metrics, non-contiguous layout kept parts laid out before the change, placed apart from the
    /// text above them, so the whole review is laid out in order once.
    func layOutInOrder() {
        guard let layout = textView.layoutManager else { return }
        layout.allowsNonContiguousLayout = false
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: (textView.string as NSString).length))
        layout.allowsNonContiguousLayout = true
    }

    /// Laying out a line of megabytes unwrapped froze the editor, so a review holding one wraps whatever the setting says.
    func wrapRows() {
        wrap(textView, style.settings.wrapsLines || document.rows.contains { $0.text.utf16.count > EditorView.longLine })
    }

    /// Non-contiguous layout knows a line's place only once the text above it is laid out, so a scroll past the first
    /// row lays out the review through a screen below that row. A file too short to fill that screen stops where the review ends.
    func scroll(toRow index: Int) {
        guard let layout = textView.layoutManager, let container = textView.textContainer, index > 0, document.starts.indices.contains(index) else {
            contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: 0))
            reflectScrolledClipView(contentView)
            return
        }
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: NSMaxRange(document.range(ofRow: index))))
        let origin = textView.textContainerOrigin.y
        let row = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: document.starts[index]), effectiveRange: nil)
        layout.ensureLayout(forBoundingRect: NSRect(x: 0, y: row.minY, width: container.size.width, height: contentView.bounds.height), in: container)
        var top = row.minY + origin
        if layout.firstUnlaidCharacterIndex() >= (textView.string as NSString).length {
            let last = layout.fragments(of: document.range(ofRow: document.rows.count - 1))
            let bottom = max(last.maxY, layout.extraLineFragmentRect.maxY) + origin + textView.textContainerInset.height
            top = min(top, max(0, bottom - contentView.bounds.height))
        }
        contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: top))
        reflectScrolledClipView(contentView)
    }

    /// The row at the top of the screen, and how far the screen sits below that row's top.
    var topRow: (row: Int, offset: CGFloat)? {
        guard let index = firstVisibleIndex else { return nil }
        return (index, textView.visibleRect.minY - top(ofRow: index))
    }

    /// Lays out only through the row, so a split review can follow its other side on every scroll. The text view's
    /// height is stale until then, so it never clamps: both sides hold rows of equal height, so the leader's place fits.
    func scroll(toRow index: Int, offset: CGFloat, exact: Bool = true, sideways: CGFloat? = nil) {
        guard let layout = textView.layoutManager, document.starts.indices.contains(index) else { return }
        let row = document.range(ofRow: index)
        layout.ensureLayout(forCharacterRange: exact ? NSRange(location: 0, length: NSMaxRange(row)) : row)
        let left = sideways.map { $0 - contentView.contentInsets.left } ?? contentView.bounds.minX
        contentView.scroll(to: NSPoint(x: left, y: max(0, top(ofRow: index) + offset)))
        reflectScrolledClipView(contentView)
    }

    /// The gutter and AppKit's scroller inset cover the edges of the clip view, and the clip scrolls the text under both.
    var textWidth: CGFloat {
        contentSize.width - contentView.contentInsets.left - contentView.contentInsets.right
    }

    var sidewaysOffset: CGFloat {
        contentView.bounds.minX + contentView.contentInsets.left
    }

    var reach: CGFloat {
        guard textView.isHorizontallyResizable, let layout = textView.layoutManager, let container = textView.textContainer else { return 0 }
        return max(contentSize.width, layout.usedRect(for: container).width + 2 * textView.textContainerInset.width) - textWidth
    }

    private func top(ofRow index: Int) -> CGFloat {
        guard let layout = textView.layoutManager else { return 0 }
        let glyph = layout.glyphIndexForCharacter(at: document.starts[index])
        return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + textView.textContainerOrigin.y
    }
}
