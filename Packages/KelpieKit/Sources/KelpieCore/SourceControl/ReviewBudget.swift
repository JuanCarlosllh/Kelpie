public enum ReviewChoice: Equatable, Sendable {
    case load, tooLarge, leftOut
}

/// Which files a review reads, in section order, before git prints any patch.
public enum ReviewBudget {
    public static let bytes = 8 << 20
    public static let files = 500

    /// `sides` holds the sizes of each file's old and new text, or nil for a binary file.
    public static func choose(sides: [(old: Int, new: Int)?]) -> (choices: [ReviewChoice], more: Int) {
        var used = 0
        let choices = sides.prefix(files).map { size -> ReviewChoice in
            guard let size else { return .load }
            guard max(size.old, size.new) <= bytes else { return .tooLarge }
            guard used + size.old + size.new <= bytes else { return .leftOut }
            used += size.old + size.new
            return .load
        }
        return (choices, max(0, sides.count - files))
    }
}
