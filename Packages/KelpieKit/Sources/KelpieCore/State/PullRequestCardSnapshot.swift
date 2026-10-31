public struct PullRequestCardSnapshot: Codable, Sendable, Equatable {
    /// The card's own window number, for `screenshot --window`.
    public let window: Int
    public let space: String
    public let number: Int
    public let isPinned: Bool

    public init(window: Int, space: String, number: Int, isPinned: Bool) {
        self.window = window
        self.space = space
        self.number = number
        self.isPinned = isPinned
    }
}
