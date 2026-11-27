import AppKit

/// Draws what an attribute cannot: the bar beside a quote, a rule's line, and the pills behind chips and inline code.
final class ReplyLayoutManager: NSLayoutManager {
    override init() {
        super.init()
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, glyphsToShow.length > 0 else { return }
        var page = NSRange()
        guard let container = textContainer(forGlyphAt: glyphsToShow.location, effectiveRange: &page) else { return }
        let shown = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let whole = NSRange(location: 0, length: storage.length)
        var drawn = shown.location
        while drawn < NSMaxRange(shown) {
            var quote = NSRange()
            if storage.attribute(.replyQuote, at: drawn, longestEffectiveRange: &quote, in: whole) != nil {
                let glyphs = NSIntersectionRange(glyphRange(forCharacterRange: quote, actualCharacterRange: nil), page)
                let lines = boundingRect(forGlyphRange: glyphs, in: container)
                ReplyStyle.quoteBar.setFill()
                NSRect(x: origin.x, y: origin.y + lines.minY, width: 3, height: lines.height).fill()
            }
            drawn = max(NSMaxRange(quote), drawn + 1)
        }
        let canvas = PageCanvas(container: container, glyphs: page, origin: origin)
        drawChips(in: shown, of: storage, on: canvas)
        storage.enumerateAttribute(.replyLozenge, in: shown) { value, range, _ in
            guard let lozenge = value as? ReplyLozenge else { return }
            fillPills(range, ReplyStyle.lozengeFill(lozenge.tint), outset: 0, on: canvas)
        }
        storage.enumerateAttribute(.replyCode, in: shown) { value, range, _ in
            guard value != nil else { return }
            fillPills(range, ReplyStyle.inlineCodeFill, outset: ReplyStyle.codeOutset, on: canvas)
        }
        let width = container.size.width < 100_000 ? container.size.width : usedRect(for: container).width
        storage.enumerateAttribute(.replyRowRule, in: shown) { value, range, _ in
            guard value != nil else { return }
            let line = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            ReplyStyle.rowRule.setFill()
            NSRect(x: origin.x, y: origin.y + (line.maxY - ReplyStyle.rowSpacing / 2).rounded(), width: width, height: 1).fill()
        }
        storage.enumerateAttribute(.replyRule, in: shown) { value, range, _ in
            guard value != nil else { return }
            let line = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            NSColor.separatorColor.setFill()
            NSRect(x: origin.x, y: origin.y + (line.midY - 0.5).rounded(), width: width, height: 1).fill()
        }
    }
}

/// The page a layout manager draws into: its container, the glyphs it holds and where it sits in its view.
private struct PageCanvas {
    let container: NSTextContainer
    let glyphs: NSRange
    let origin: NSPoint
}

private extension ReplyLayoutManager {
    /// A chip's pill, and its picture where the chip opens, which may be on an earlier page.
    func drawChips(in shown: NSRange, of storage: NSTextStorage, on canvas: PageCanvas) {
        storage.enumerateAttribute(.replyChip, in: shown) { value, range, _ in
            guard let chip = value as? ReplyChip else { return }
            let pills = fillPills(range, chip.fill, outset: 0, on: canvas)
            let opens = range.location == 0 || storage.attribute(.replyChip, at: range.location - 1, effectiveRange: nil) as? ReplyChip !== chip
            guard opens, let first = pills.first else { return }
            if let image = chip.image {
                Self.draw(image, in: first)
            } else if let symbol = chip.symbol {
                Self.draw(symbol, colour: chip.symbolColour, in: first)
            }
        }
    }

    /// One rounded pill per line the span covers, as tall as its font rather than its line, so line spacing never stretches it.
    @discardableResult
    func fillPills(_ characters: NSRange, _ fill: NSColor, outset: CGFloat, on canvas: PageCanvas) -> [NSRect] {
        let glyphs = NSIntersectionRange(glyphRange(forCharacterRange: characters, actualCharacterRange: nil), canvas.glyphs)
        guard glyphs.length > 0, let storage = textStorage else { return [] }
        var pills: [NSRect] = []
        fill.setFill()
        var index = glyphs.location
        while index < NSMaxRange(glyphs) {
            var line = NSRange()
            let fragment = lineFragmentRect(forGlyphAt: index, effectiveRange: &line)
            let piece = NSIntersectionRange(line, glyphs)
            guard piece.length > 0 else { break }
            let span = boundingRect(forGlyphRange: piece, in: canvas.container)
            let font = storage.attribute(.font, at: characterIndexForGlyph(at: piece.location), effectiveRange: nil) as? NSFont ?? ReplyStyle.body
            let baseline = fragment.minY + location(forGlyphAt: piece.location).y
            let pill = NSRect(
                x: canvas.origin.x + span.minX - outset, y: canvas.origin.y + baseline - font.ascender - 1,
                width: span.width + 2 * outset, height: font.ascender - font.descender + 2,
            )
            NSBezierPath(roundedRect: pill, xRadius: ReplyStyle.pillRadius, yRadius: ReplyStyle.pillRadius).fill()
            pills.append(pill)
            index = NSMaxRange(piece)
        }
        return pills
    }

    /// In the room the chip's widened opening space makes, in the colour of its title.
    static func draw(_ symbol: String, colour: NSColor, in pill: NSRect) {
        guard let image = SymbolImages.shared.image(symbol, colour: colour) else { return }
        draw(image, in: pill)
    }

    static func draw(_ image: NSImage, in pill: NSRect) {
        let side = ReplyStyle.chipIconSize
        let scale = min(1, side / image.size.width, side / image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let box = NSRect(x: pill.minX + 4 + (side - size.width) / 2, y: pill.midY - size.height / 2, width: size.width, height: size.height)
        image.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

extension ReplyLayoutManager: NSLayoutManagerDelegate {
    /// A chip moves to the next line whole, so its pill never splits in two.
    func layoutManager(_ layoutManager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt index: Int) -> Bool {
        guard index > 0, let storage = layoutManager.textStorage, index < storage.length,
              let chip = storage.attribute(.replyChip, at: index, effectiveRange: nil) as? ReplyChip
        else { return true }
        return storage.attribute(.replyChip, at: index - 1, effectiveRange: nil) as? ReplyChip !== chip
    }
}

/// A chip's symbol made once per name and colour, since a page draws every chip again on each redraw.
/// Nothing ties a layout manager to the main thread, so a lock guards the images.
private final class SymbolImages: @unchecked Sendable {
    static let shared = SymbolImages()
    private let lock = NSLock()
    private var images: [String: NSImage] = [:]

    func image(_ name: String, colour: NSColor) -> NSImage? {
        let key = "\(name) \(colour.description)"
        lock.lock()
        defer { lock.unlock() }
        if let known = images[key] { return known }
        let configuration = NSImage.SymbolConfiguration(pointSize: ReplyStyle.chipIconSize - 1, weight: .semibold)
            .applying(.init(hierarchicalColor: colour))
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
        images[key] = image
        return image
    }
}
