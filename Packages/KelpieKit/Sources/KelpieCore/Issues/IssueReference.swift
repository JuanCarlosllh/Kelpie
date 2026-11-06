public struct IssueReference: Hashable, Sendable {
    public let tracker: String
    public let key: String

    public init(tracker: String, key: String) {
        self.tracker = tracker
        self.key = key
    }
}
