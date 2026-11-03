/// What a review asks git for: the unchanged lines around each change, and whether whitespace counts.
public struct DiffOptions: Equatable, Sendable {
    public var contextLines: Int
    public var ignoresWhitespace: Bool

    public init(contextLines: Int, ignoresWhitespace: Bool) {
        self.contextLines = contextLines
        self.ignoresWhitespace = ignoresWhitespace
    }

    public init(values: SettingValues = SettingValues()) {
        let context = if case let .number(number) = values.resolved(.diffContextLines) { Int(number) } else { 3 }
        self.init(contextLines: context, ignoresWhitespace: values.resolved(.diffIgnoreWhitespace) == .bool(true))
    }
}
