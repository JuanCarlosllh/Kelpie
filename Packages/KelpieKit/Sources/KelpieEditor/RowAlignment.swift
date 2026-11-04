import AppKit

/// Each row of a split review takes the height of its taller side, so the two sides stay row for row.
/// A side lays out its own rows; a row the other side has not laid out yet is measured on a private layout,
/// because asking a layout manager for geometry while the other lays out can re-enter it.
@MainActor
final class RowAlignment: NSObject, @preconcurrency NSLayoutManagerDelegate {
    private final class Measure {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))

        init() {
            layout.allowsNonContiguousLayout = false
            layout.addTextContainer(container)
            storage.addLayoutManager(layout)
        }
    }

    private let sides: [DiffView]
    private let measures = [Measure(), Measure()]
    /// Heights from the top of a row's text to the bottom of its last line, without padding, so a header's gap never counts.
    private var heights: [[Int: CGFloat]] = [[:], [:]]
    private var tops: [(row: Int, top: CGFloat)?] = [nil, nil]
    /// Every row that fits one line on a side has the same height, so one measured row stands for all of them.
    private var lineHeights: [CGFloat?] = [nil, nil]
    private var columns: [[Int?]] = [[], []]
    private var codeFont: (font: NSFont, advance: CGFloat?)?

    init(old: DiffView, new: DiffView) {
        sides = [old, new]
        super.init()
        for side in sides {
            side.textView.layoutManager?.delegate = self
        }
    }

    /// After a change of width or of documents. Lays both sides out again with the new heights.
    func reset() {
        heights = [[:], [:]]
        tops = [nil, nil]
        lineHeights = [nil, nil]
        for side in sides {
            guard let layout = side.textView.layoutManager else { continue }
            let all = NSRange(location: 0, length: (side.textView.string as NSString).length)
            layout.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
            layout.invalidateDisplay(forCharacterRange: all)
            side.verticalRulerView?.needsDisplay = true
        }
    }

    /// After a change of documents or of style, which also changes what fits one line.
    func reload() {
        columns = [[], []]
        reset()
    }

    // swiftlint:disable:next function_parameter_count
    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>,
        baselineOffset _: UnsafeMutablePointer<CGFloat>,
        in _: NSTextContainer,
        forGlyphRange glyphRange: NSRange,
    ) -> Bool {
        guard let side = sides.firstIndex(where: { $0.textView.layoutManager === layoutManager }) else { return false }
        let characters = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let document = sides[side].document
        let row = document.row(at: characters.location)
        guard document.rows.indices.contains(row) else { return false }
        if characters.location == document.starts[row] { tops[side] = (row, lineFragmentUsedRect.pointee.minY) }
        guard NSMaxRange(characters) == NSMaxRange(document.range(ofRow: row)) else { return false }
        if let top = tops[side], top.row == row { heights[side][row] = lineFragmentRect.pointee.maxY - top.top }
        let padding = padding(of: row, on: side)
        guard padding > 0 else { return false }
        lineFragmentRect.pointee.size.height += padding
        return true
    }

    private func padding(of row: Int, on side: Int) -> CGFloat {
        guard sides[0].document.rows.count == sides[1].document.rows.count else { return 0 }
        let other = 1 - side
        guard fitsOneLine(row, on: other) else { return max(0, height(of: row, on: other) - height(of: row, on: side)) }
        return fitsOneLine(row, on: side) ? 0 : max(0, lineHeight(on: other, measuring: row) - height(of: row, on: side))
    }

    /// A code row of printable ASCII and tabs that fits the width takes one line in the code font on either side.
    private func fitsOneLine(_ row: Int, on side: Int) -> Bool {
        let view = sides[side]
        guard let count = columns(of: row, on: side), let advance = monospacedAdvance(of: view.style.font),
              let container = view.textView.textContainer
        else { return false }
        return CGFloat(count) * advance <= container.size.width - 2 * container.lineFragmentPadding
    }

    private func columns(of row: Int, on side: Int) -> Int? {
        let document = sides[side].document
        if columns[side].count != document.rows.count {
            let tab = sides[side].style.settings.tabWidth
            columns[side] = document.rows.map { $0.kind == .file ? nil : Self.columns(of: $0.text, tab: tab) }
        }
        return columns[side][row]
    }

    /// A tab reaches at most the next tab stop, so it counts as a whole one.
    private static func columns(of text: String, tab: Int) -> Int? {
        var count = 0
        for unit in text.utf16 {
            if unit == 0x09 {
                count += tab
            } else if (0x20 ... 0x7E).contains(unit) {
                count += 1
            } else {
                return nil
            }
        }
        return count
    }

    private func monospacedAdvance(of font: NSFont) -> CGFloat? {
        if let codeFont, codeFont.font === font { return codeFont.advance }
        let width = { (glyph: String) in (glyph as NSString).size(withAttributes: [.font: font]).width }
        let advance = width("i") == width("M") ? width("0") : nil
        codeFont = (font, advance)
        return advance
    }

    private func lineHeight(on side: Int, measuring row: Int) -> CGFloat {
        if let known = lineHeights[side] { return known }
        let height = height(of: row, on: side)
        lineHeights[side] = height
        return height
    }

    private func height(of row: Int, on side: Int) -> CGFloat {
        if let known = heights[side][row] { return known }
        let view = sides[side]
        guard let storage = view.textView.textStorage, let container = view.textView.textContainer else { return 0 }
        let measure = measures[side]
        measure.container.size = NSSize(width: container.size.width, height: CGFloat.greatestFiniteMagnitude)
        measure.container.lineFragmentPadding = container.lineFragmentPadding
        measure.storage.setAttributedString(storage.attributedSubstring(from: view.document.range(ofRow: row)))
        let height = measure.layout.band(of: NSRange(location: 0, length: measure.storage.length)).height
        heights[side][row] = height
        return height
    }
}
