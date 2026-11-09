import AppKit

/// AppKit gives a drag to the deepest view registered for one of its types, and never to an enclosing one, so the text passes on the drags that its host takes.
class EditorTextView: NSTextView {
    private weak var host: NSView?
    private var holdsDisplay = false

    var style = EditorStyle() {
        didSet { needsDisplay = true }
    }

    /// The paragraph of the insertion point, across the width, in an editable view with no selection.
    var currentLineBand: NSRect? {
        guard isEditable, style.settings.highlightsLine, selectedRange().length == 0, let layout = layoutManager else { return nil }
        let text = string as NSString
        let line = text.lineRange(for: NSRange(location: min(selectedRange().location, text.length), length: 0))
        let fragment = line.length == 0 ? layout.extraLineFragmentRect : layout.fragments(of: line)
        return NSRect(x: bounds.minX, y: fragment.minY + textContainerOrigin.y, width: bounds.width, height: fragment.height)
    }

    /// Spaces reach the next tab stop, counting a tab already on the line as reaching its own stop.
    override func insertTab(_ sender: Any?) {
        guard isEditable, style.settings.insertsSpaces else { return super.insertTab(sender) }
        let width = style.settings.tabWidth
        let text = string as NSString
        let location = selectedRange().location
        var column = 0
        for offset in text.lineRange(for: NSRange(location: location, length: 0)).location ..< location {
            column = text.character(at: offset) == 0x09 ? (column / width + 1) * width : column + 1
        }
        insertText(String(repeating: " ", count: width - column % width), replacementRange: selectedRange())
    }

    /// Each temporary attribute makes AppKit find the glyphs on screen again, which costs up to 0.3 ms with lines tighter
    /// than the font and the layout incomplete above the screen, so a batch of colours invalidates the display once.
    func paintColours(over range: NSRange, _ paint: (NSLayoutManager) -> Void) {
        guard let layout = layoutManager else { return }
        holdsDisplay = true
        paint(layout)
        holdsDisplay = false
        layout.invalidateDisplay(forCharacterRange: range)
    }

    override func setNeedsDisplay(_ rect: NSRect, avoidAdditionalLayout flag: Bool) {
        guard !holdsDisplay else { return }
        super.setNeedsDisplay(rect, avoidAdditionalLayout: flag)
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        let before = currentLineBand
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        for band in [before, currentLineBand].compactMap(\.self) {
            setNeedsDisplay(band)
        }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        if let band = currentLineBand {
            style.colours.currentLine.setFill()
            band.intersection(rect).fill(using: .sourceOver)
        }
        guard let column = style.settings.pageGuide else { return }
        let left = textContainerOrigin.x + (textContainer?.lineFragmentPadding ?? 0) + CGFloat(column) * style.advance
        style.colours.guide.setFill()
        NSRect(x: left, y: rect.minY, width: 1, height: rect.height).intersection(rect).fill(using: .sourceOver)
    }

    /// Marks are drawn over the text, never put in it, so a copy or a save gives the plain text.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard style.settings.invisibles != .none, let layout = layoutManager, let container = textContainer else { return }
        let origin = textContainerOrigin
        let glyphs = layout.glyphRange(forBoundingRect: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y), in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let text = string as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: style.font, .foregroundColor: style.colours.invisible]
        for offset in Invisibles.offsets(in: text, range: characters, trailingOnly: style.settings.invisibles == .trailing) {
            let glyph = layout.glyphIndexForCharacter(at: offset)
            let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let location = layout.location(forGlyphAt: glyph)
            let mark: NSString = text.character(at: offset) == 0x09 ? "→" : "·"
            let point = NSPoint(x: origin.x + fragment.minX + location.x, y: origin.y + fragment.minY + location.y - style.font.ascender)
            mark.draw(at: point, withAttributes: attributes)
        }
    }

    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        host = (enclosingScrollView as? any DragHosting)?.dragHost(for: info.draggingPasteboard.types ?? [])
        return host?.draggingEntered(info) ?? super.draggingEntered(info)
    }

    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        host?.draggingUpdated(info) ?? super.draggingUpdated(info)
    }

    override func draggingExited(_ info: NSDraggingInfo?) {
        guard let host else { return super.draggingExited(info) }
        host.draggingExited(info)
        self.host = nil
    }

    override func prepareForDragOperation(_ info: NSDraggingInfo) -> Bool {
        host != nil || super.prepareForDragOperation(info)
    }

    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        guard let host else { return super.performDragOperation(info) }
        self.host = nil
        return host.performDragOperation(info)
    }

    override func concludeDragOperation(_ info: NSDraggingInfo?) {
        if host == nil { super.concludeDragOperation(info) }
    }
}
