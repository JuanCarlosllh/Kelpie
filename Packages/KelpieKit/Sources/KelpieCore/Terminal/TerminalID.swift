public struct TerminalID: RawRepresentable, Hashable, Codable, Sendable, Comparable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static func < (lhs: TerminalID, rhs: TerminalID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
