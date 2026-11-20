import AppKit
import KelpieCore

/// Numbers the lines that the TextKit 1 layout manager has laid out in the visible rectangle, and marks what the branch changed.
@MainActor
final class LineNumberRuler: NSRulerView {
    private static let padding = 8.0
    private static let markWidth = 3.0
    private static let keptNumbers = 512
    private let textView: NSTextView
    /// Typesetting a number costs far more than drawing it, and a scroll draws the same numbers again on every tick.
    private var numbers: [Int: CTLine] = [:]
    private var numbersFont: NSFont?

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

    private var editor: EditorView? {
        scrollView as? EditorView
    }

    private var lines: LineStarts? {
        editor?.lines
    }

    private var marks: [LineMark] {
        editor?.changeMarks ?? []
    }

    /// Without numbers only the column of the change marks stays.
    func updateThickness() {
        guard let style = editor?.style else { return }
        let thickness: Double
        if style.settings.showsLineNumbers {
            let digits = max(2, String(lines?.count ?? 1).count)
            let digit = ("0" as NSString).size(withAttributes: [.font: style.gutterFont]).width
            thickness = (Double(digits) * digit + 2 * Self.padding + Self.markWidth).rounded(.up)
        } else {
            thickness = (Self.padding + Self.markWidth).rounded(.up)
        }
        if ruleThickness != thickness { ruleThickness = thickness }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let colours = editor?.style.colours else { return }
        colours.background.setFill()
        dirtyRect.fill()
        drawHashMarksAndLabels(in: dirtyRect)
        for (mark, rect) in markRects(within: shownLines) {
            Self.color(of: mark.kind, in: colours).setFill()
            rect.fill()
        }
    }

    override func drawHashMarksAndLabels(in _: NSRect) {
        guard let style = editor?.style, style.settings.showsLineNumbers,
              let layout = textView.layoutManager, let container = textView.textContainer, let lines
        else { return }
        let text = textView.string as NSString
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let digit = ("0" as NSString).size(withAttributes: [.font: style.gutterFont])
        style.colours.lineNumber.setFill()
        var index = text.lineRange(for: NSRange(location: visible.location, length: 0)).location
        var number = lines.line(at: index) + 1
        while index < NSMaxRange(visible) {
            let line = text.lineRange(for: NSRange(location: index, length: 0))
            let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: line.location), effectiveRange: nil)
            label(number, at: fragment, digit: digit, font: style.gutterFont)
            number += 1
            index = NSMaxRange(line)
        }
        if index == text.length, text.length == 0 || text.character(at: text.length - 1) == 0x0A {
            label(number, at: layout.extraLineFragmentRect, digit: digit, font: style.gutterFont)
        }
    }

    /// A click on a changed or removed mark shows the lines the base had there.
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let rects = markRects(within: shownLines)
        guard let (mark, rect) = rects.first(where: { $0.1.insetBy(dx: -4, dy: -2).contains(point) }), !mark.oldLines.isEmpty else {
            return super.mouseDown(with: event)
        }
        let label = NSTextField(wrappingLabelWithString: mark.oldLines.prefix(40).joined(separator: "\n"))
        label.font = .monospacedSystemFont(ofSize: editor?.style.gutterFont.pointSize ?? 11, weight: .regular)
        label.textColor = .secondaryLabelColor
        let controller = NSViewController()
        controller.view = NSStackView(views: [label])
        (controller.view as? NSStackView)?.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.show(relativeTo: rect, of: self, preferredEdge: .maxX)
    }

    /// The gutter font has digits of one width, so a number is measured from its length. It takes the fill colour of the context.
    private func label(_ number: Int, at fragment: NSRect, digit: NSSize, font: NSFont) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let line = typeset(number, in: font)
        let top = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y + (fragment.height - digit.height) / 2
        let width = Double(String(number).utf8.count) * digit.width
        // AppKit's string drawing, which this replaces, puts the baseline a whole number of points below the top of the text.
        let baseline = top + font.ascender.rounded()
        let scale = window?.backingScaleFactor ?? 2
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: ruleThickness - Self.padding - Self.markWidth - width, y: (baseline * scale).rounded() / scale)
        CTLineDraw(line, context)
    }

    private func typeset(_ number: Int, in font: NSFont) -> CTLine {
        if numbersFont != font || numbers.count >= Self.keptNumbers {
            numbers = [:]
            numbersFont = font
        }
        if let line = numbers[number] { return line }
        let fromContext = NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(number), attributes: [.font: font, fromContext: true]))
        numbers[number] = line
        return line
    }

    /// The lines on screen and one beyond each end, from 1, so a removal's bar on the edge of the screen still draws.
    var shownLines: ClosedRange<Int>? {
        guard let lines, let layout = textView.layoutManager, let container = textView.textContainer else { return nil }
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let shown = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return lines.line(at: shown.location) ... lines.line(at: max(shown.location, NSMaxRange(shown) - 1)) + 2
    }

    /// A removal is a short bar on the boundary below its line. Within `shown`, marks off screen are skipped and a mark that
    /// runs off screen is cut there, so a draw asks the layout only for lines it has already laid out.
    func markRects(within shown: ClosedRange<Int>? = nil) -> [(LineMark, NSRect)] {
        guard let lines, !marks.isEmpty, let layout = textView.layoutManager else { return [] }
        let length = (textView.string as NSString).length
        func fragment(_ line: Int) -> NSRect {
            guard lines.starts.indices.contains(line - 1), lines.starts[line - 1] < length else { return layout.extraLineFragmentRect }
            let end = lines.starts.indices.contains(line) ? lines.starts[line] : length
            return layout.fragments(of: NSRange(location: lines.starts[line - 1], length: end - lines.starts[line - 1]))
        }
        func ruler(_ rect: NSRect) -> NSRect {
            let top = convert(NSPoint(x: 0, y: rect.minY + textView.textContainerOrigin.y), from: textView).y
            return NSRect(x: ruleThickness - Self.markWidth, y: top, width: Self.markWidth, height: rect.height)
        }
        return marks.compactMap { mark in
            guard mark.kind == .removed else {
                let first = max(mark.line, shown?.lowerBound ?? mark.line)
                let last = min(mark.line + mark.count - 1, shown?.upperBound ?? .max)
                guard first <= last else { return nil }
                return (mark, ruler(fragment(first)).union(ruler(fragment(last))))
            }
            if let shown, !shown.contains(max(mark.line, 1)) { return nil }
            let edge = mark.line == 0 ? ruler(fragment(1)).minY : ruler(fragment(mark.line)).maxY
            return (mark, NSRect(x: ruleThickness - Self.markWidth, y: edge - 2, width: Self.markWidth, height: 4))
        }
    }

    private static func color(of kind: LineMark.Kind, in colours: EditorColours) -> NSColor {
        switch kind {
        case .added: colours.added
        case .changed: colours.modified
        case .removed: colours.removed
        }
    }
}
