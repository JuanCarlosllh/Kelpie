/// One number space for every tab, whatever it shows.
public struct TabID: RawRepresentable, Hashable, Codable, Sendable, Comparable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static func < (lhs: TabID, rhs: TabID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
