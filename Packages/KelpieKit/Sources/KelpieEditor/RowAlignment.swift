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
    private var advances: [NSFont: CGFloat] = [:]
    private var monospaced: [NSFont: Bool] = [:]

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
        for side in sides {
            guard let layout = side.textView.layoutManager else { continue }
            let all = NSRange(location: 0, length: (side.textView.string as NSString).length)
            layout.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
            layout.invalidateDisplay(forCharacterRange: all)
            side.verticalRulerView?.needsDisplay = true
        }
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
        if fitsOneLine(row, on: 0), fitsOneLine(row, on: 1) { return 0 }
        return max(0, height(of: row, on: 1 - side) - height(of: row, on: side))
    }

    /// A code row of printable ASCII that fits the width takes one line in the code font on either side.
    private func fitsOneLine(_ row: Int, on side: Int) -> Bool {
        let view = sides[side]
        let text = view.document.rows[row].text
        guard view.document.rows[row].kind != .file,
              text.utf16.allSatisfy({ (0x20 ... 0x7E).contains($0) }),
              let container = view.textView.textContainer,
              isMonospaced(view.style.font)
        else { return false }
        return CGFloat(text.utf16.count) * advance(of: view.style.font) <= container.size.width - 2 * container.lineFragmentPadding
    }

    private func advance(of font: NSFont) -> CGFloat {
        if let advance = advances[font] { return advance }
        let advance = ("0" as NSString).size(withAttributes: [.font: font]).width
        advances[font] = advance
        return advance
    }

    private func isMonospaced(_ font: NSFont) -> Bool {
        if let known = monospaced[font] { return known }
        let width = { (glyph: String) in (glyph as NSString).size(withAttributes: [.font: font]).width }
        let same = width("i") == width("M")
        monospaced[font] = same
        return same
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
