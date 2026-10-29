public struct PaneID: RawRepresentable, Hashable, Codable, Sendable, Comparable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static func < (lhs: PaneID, rhs: PaneID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
