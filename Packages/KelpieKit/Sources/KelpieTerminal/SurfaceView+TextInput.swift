// Adapted from Ghostty (https://github.com/ghostty-org/ghostty), MIT licence. See THIRD_PARTY_NOTICES.md.
import AppKit
import GhosttyKit

extension SurfaceView: @preconcurrency NSTextInputClient {
    func hasMarkedText() -> Bool {
        markedText.length > 0
    }

    func markedRange() -> NSRange {
        markedText.length > 0 ? NSRange(location: 0, length: markedText.length) : NSRange()
    }

    func selectedRange() -> NSRange {
        guard let surface else { return NSRange() }
        var text = ghostty_text_s()
        guard ghostty_surface_read_selection(surface, &text) else { return NSRange() }
        defer { ghostty_surface_free_text(surface, &text) }
        return NSRange(location: Int(text.offset_start), length: Int(text.offset_len))
    }

    func setMarkedText(_ string: Any, selectedRange _: NSRange, replacementRange _: NSRange) {
        switch string {
        case let attributed as NSAttributedString: markedText = NSMutableAttributedString(attributedString: attributed)
        case let plain as String: markedText = NSMutableAttributedString(string: plain)
        default: return
        }
        if keyTextAccumulator == nil { syncPreedit() }
    }

    func unmarkText() {
        guard markedText.length > 0 else { return }
        markedText.mutableString.setString("")
        syncPreedit()
    }

    func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        []
    }

    func attributedSubstring(forProposedRange range: NSRange, actualRange _: NSRangePointer?) -> NSAttributedString? {
        guard let surface, range.length > 0 else { return nil }
        var text = ghostty_text_s()
        guard ghostty_surface_read_selection(surface, &text) else { return nil }
        defer { ghostty_surface_free_text(surface, &text) }
        return NSAttributedString(string: String(cString: text.text))
    }

    func characterIndex(for _: NSPoint) -> Int {
        0
    }

    func firstRect(forCharacterRange range: NSRange, actualRange _: NSRangePointer?) -> NSRect {
        guard let surface else { return NSRect(origin: frame.origin, size: .zero) }
        let cell = cellSize
        var left = 0.0
        var top = 0.0
        var width = Double(cell.width)
        var height = Double(cell.height)
        ghostty_surface_ime_point(surface, &left, &top, &width, &height)
        if range.length == 0, width > 0 {
            width = 0
            left += cell.width * Double(range.location + range.length)
        }
        let rect = convert(NSRect(x: left, y: frame.height - top, width: width, height: max(height, cell.height)), to: nil)
        return window?.convertToScreen(rect) ?? rect
    }

    func insertText(_ string: Any, replacementRange _: NSRange) {
        guard NSApp.currentEvent != nil else { return }
        let characters: String
        switch string {
        case let attributed as NSAttributedString: characters = attributed.string
        case let plain as String: characters = plain
        default: return
        }
        unmarkText()
        if var accumulated = keyTextAccumulator {
            accumulated.append(characters)
            keyTextAccumulator = accumulated
            return
        }
        if !characters.isEmpty { _ = committedText(GHOSTTY_ACTION_PRESS, text: characters) }
    }
}
