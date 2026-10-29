public enum Side: String, CaseIterable, Sendable {
    case left, right, up, down

    var direction: SplitDirection {
        switch self {
        case .left, .right: .right
        case .up, .down: .down
        }
    }

    var comesFirst: Bool {
        self == .left || self == .up
    }
}

/// Where the second child of a split sits.
public enum SplitDirection: String, Codable, Sendable {
    case right, down
}
