public struct TerminalID: RawRepresentable, Hashable, Codable, Sendable, Comparable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static func < (lhs: TerminalID, rhs: TerminalID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public extension TerminalID {
    static func target(in arguments: [String: String]) throws(CommandError) -> TerminalID? {
        if let unknown = arguments.keys.sorted().first(where: { $0 != "terminal" }) {
            throw .invalidArguments("unknown argument \(unknown)")
        }
        guard let value = arguments["terminal"] else { return nil }
        guard let number = Int(value), number > 0 else {
            throw .invalidArguments("terminal must be a terminal ID from kelpie state")
        }
        return TerminalID(rawValue: number)
    }
}
