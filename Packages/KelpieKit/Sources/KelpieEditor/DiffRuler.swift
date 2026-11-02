import AppKit

/// The old and the new line number of each row the TextKit 1 layout manager has laid out on screen.
@MainActor
final class DiffRuler: NSRulerView {
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    private static let padding = 8.0
    private let textView: NSTextView
    private var column = 0.0

    var document: DiffDocument? {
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
        column = (Double(digits) * ("0" as NSString).size(withAttributes: [.font: Self.font]).width + Self.padding).rounded(.up)
        let thickness = 2 * column + Self.padding
        if ruleThickness != thickness { ruleThickness = thickness }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in _: NSRect) {
        guard let document, let layout = textView.layoutManager, let container = textView.textContainer else { return }
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let attributes: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: NSColor.secondaryLabelColor]
        var index = document.row(at: visible.location)
        while index < document.rows.count, document.starts[index] <= NSMaxRange(visible) {
            let row = document.rows[index]
            let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: document.starts[index]), effectiveRange: nil)
            label(row.oldNumber, right: column, at: fragment, attributes: attributes)
            label(row.newNumber, right: 2 * column, at: fragment, attributes: attributes)
            index += 1
        }
    }

    private func label(_ number: Int?, right: Double, at fragment: NSRect, attributes: [NSAttributedString.Key: Any]) {
        guard let number else { return }
        let top = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y
        let string = String(number) as NSString
        let size = string.size(withAttributes: attributes)
        string.draw(at: NSPoint(x: right - size.width, y: top + (fragment.height - size.height) / 2), withAttributes: attributes)
    }
}
