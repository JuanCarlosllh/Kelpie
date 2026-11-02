import AppKit

/// Numbers the lines that the TextKit 1 layout manager has laid out in the visible rectangle.
@MainActor
final class LineNumberRuler: NSRulerView {
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    private static let padding = 8.0
    private let textView: NSTextView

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

    private var lines: LineStarts? {
        (scrollView as? EditorView)?.lines
    }

    func updateThickness() {
        let digits = max(2, String(lines?.count ?? 1).count)
        let digit = ("0" as NSString).size(withAttributes: [.font: Self.font]).width
        let thickness = (Double(digits) * digit + 2 * Self.padding).rounded(.up)
        if ruleThickness != thickness { ruleThickness = thickness }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in _: NSRect) {
        guard let layout = textView.layoutManager, let container = textView.textContainer, let lines else { return }
        let text = textView.string as NSString
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let attributes: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: NSColor.secondaryLabelColor]
        var index = text.lineRange(for: NSRange(location: visible.location, length: 0)).location
        var number = lines.line(at: index) + 1
        while index < NSMaxRange(visible) {
            let line = text.lineRange(for: NSRange(location: index, length: 0))
            let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: line.location), effectiveRange: nil)
            label(number, at: fragment, attributes: attributes)
            number += 1
            index = NSMaxRange(line)
        }
        if index == text.length, text.length == 0 || text.character(at: text.length - 1) == 0x0A {
            label(number, at: layout.extraLineFragmentRect, attributes: attributes)
        }
    }

    private func label(_ number: Int, at fragment: NSRect, attributes: [NSAttributedString.Key: Any]) {
        let top = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y
        let string = String(number) as NSString
        let size = string.size(withAttributes: attributes)
        let baseline = top + (fragment.height - size.height) / 2
        string.draw(at: NSPoint(x: ruleThickness - Self.padding - size.width, y: baseline), withAttributes: attributes)
    }
}
