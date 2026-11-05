/// An open set of tab kinds, so a new kind adds a constant instead of a case that every switch must learn.
public struct TabKind: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let file = TabKind(rawValue: "file")
    public static let diff = TabKind(rawValue: "diff")
    public static let markdown = TabKind(rawValue: "markdown")
    public static let browser = TabKind(rawValue: "browser")
}
