import Foundation

enum Invisibles {
    /// The spaces and tabs inside the range. Trailing ones follow the last other character of their whole line.
    static func offsets(in text: NSString, range: NSRange, trailingOnly: Bool) -> [Int] {
        let lines = text.lineRange(for: range)
        var offsets: [Int] = []
        var index = lines.location
        while index < NSMaxRange(lines) {
            let line = text.lineRange(for: NSRange(location: index, length: 0))
            var end = NSMaxRange(line)
            while end > line.location, isNewline(text.character(at: end - 1)) {
                end -= 1
            }
            var start = line.location
            if trailingOnly {
                start = end
                while start > line.location, isBlank(text.character(at: start - 1)) {
                    start -= 1
                }
            }
            offsets += (start ..< end).filter { isBlank(text.character(at: $0)) && NSLocationInRange($0, range) }
            index = max(NSMaxRange(line), index + 1)
        }
        return offsets
    }

    private static func isBlank(_ unit: unichar) -> Bool {
        unit == 0x20 || unit == 0x09
    }

    private static func isNewline(_ unit: unichar) -> Bool {
        unit == 0x0A || unit == 0x0D
    }
}
