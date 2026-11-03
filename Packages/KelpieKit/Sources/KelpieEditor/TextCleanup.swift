import Foundation

enum TextCleanup {
    /// Last edit first, so each range stays valid while the ones before it apply.
    static func edits(in text: NSString, trimming: Bool, finalNewline: Bool) -> [TextEdit] {
        var edits: [TextEdit] = []
        var lastLineIsBlank = false
        var index = 0
        while index < text.length {
            let line = text.lineRange(for: NSRange(location: index, length: 0))
            var end = NSMaxRange(line)
            while end > line.location, isNewline(text.character(at: end - 1)) {
                end -= 1
            }
            var start = end
            while start > line.location, isBlank(text.character(at: start - 1)) {
                start -= 1
            }
            if trimming, start < end { edits.append(TextEdit(range: NSRange(location: start, length: end - start), inserted: "")) }
            lastLineIsBlank = start == line.location && end == NSMaxRange(line)
            index = max(NSMaxRange(line), index + 1)
        }
        let endsWithNewline = text.length > 0 && text.character(at: text.length - 1) == 0x0A
        let trimmedToNothing = trimming && lastLineIsBlank
        if finalNewline, text.length > 0, !endsWithNewline, !trimmedToNothing {
            edits.append(TextEdit(range: NSRange(location: text.length, length: 0), inserted: "\n"))
        }
        return edits.sorted { $0.range.location > $1.range.location }
    }

    private static func isBlank(_ unit: unichar) -> Bool {
        unit == 0x20 || unit == 0x09
    }

    private static func isNewline(_ unit: unichar) -> Bool {
        unit == 0x0A || unit == 0x0D
    }
}
