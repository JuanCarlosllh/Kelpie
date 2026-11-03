import AppKit

/// The old and the new line number of each row the TextKit 1 layout manager has laid out on screen.
@MainActor
final class DiffRuler: NSRulerView {
    private static let padding = 8.0
    private let textView: NSTextView
    private var column = 0.0

    var document: DiffDocument? {
        didSet {
            updateThickness()
            needsDisplay = true
        }
    }

    var style = EditorStyle() {
        didSet {
            updateThickness()
            needsDisplay = true
        }
    }

    init(textView: NSTextView, scrollView: NSScrollView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        clipsToBounds = true
        updateThickness()
    }

    @available(*, unavailable)
    required init(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func updateThickness() {
        let largest = document?.rows.map { max($0.oldNumber ?? 0, $0.newNumber ?? 0) }.max() ?? 0
        let digits = max(2, String(largest).count)
        column = (Double(digits) * ("0" as NSString).size(withAttributes: [.font: style.gutterFont]).width + Self.padding).rounded(.up)
        let thickness = (document?.side == nil ? 2 : 1) * column + Self.padding
        if ruleThickness != thickness { ruleThickness = thickness }
    }

    override func draw(_ dirtyRect: NSRect) {
        style.colours.background.setFill()
        dirtyRect.fill()
        for band in headerBands() {
            style.diff.drawHeader(in: band, clippedTo: dirtyRect)
        }
        drawHashMarksAndLabels(in: dirtyRect)
    }

    /// File headers continue through the gutter, so each file starts with one band from edge to edge.
    private func headerBands() -> [NSRect] {
        guard let document, let layout = textView.layoutManager, let container = textView.textContainer else { return [] }
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return document.fileRows.filter { NSMaxRange(document.range(ofRow: $0)) > visible.location && document.starts[$0] <= NSMaxRange(visible) }.map { row in
            let used = layout.band(of: document.range(ofRow: row))
            let top = convert(NSPoint(x: 0, y: used.minY + textView.textContainerOrigin.y), from: textView).y
            return NSRect(x: 0, y: top, width: ruleThickness, height: used.height)
        }
    }

    struct Label: Equatable {
        let number: Int
        let right: Double
        let fragment: NSRect
    }

    override func drawHashMarksAndLabels(in _: NSRect) {
        let attributes: [NSAttributedString.Key: Any] = [.font: style.gutterFont, .foregroundColor: style.colours.lineNumber]
        for label in labels() {
            draw(label, attributes: attributes)
        }
    }

    /// The numbers of the rows on screen. File, note and header rows have none.
    func labels() -> [Label] {
        guard let document, let layout = textView.layoutManager, let container = textView.textContainer else { return [] }
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var labels: [Label] = []
        var index = document.row(at: visible.location)
        while index < document.rows.count, document.starts[index] <= NSMaxRange(visible) {
            let row = document.rows[index]
            let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: document.starts[index]), effectiveRange: nil)
            if let old = row.oldNumber { labels.append(Label(number: old, right: column, fragment: fragment)) }
            if let new = row.newNumber { labels.append(Label(number: new, right: document.side == nil ? 2 * column : column, fragment: fragment)) }
            index += 1
        }
        return labels
    }

    private func draw(_ label: Label, attributes: [NSAttributedString.Key: Any]) {
        let top = convert(NSPoint(x: 0, y: label.fragment.minY + textView.textContainerOrigin.y), from: textView).y
        let string = String(label.number) as NSString
        let size = string.size(withAttributes: attributes)
        string.draw(at: NSPoint(x: label.right - size.width, y: top + (label.fragment.height - size.height) / 2), withAttributes: attributes)
    }
}
