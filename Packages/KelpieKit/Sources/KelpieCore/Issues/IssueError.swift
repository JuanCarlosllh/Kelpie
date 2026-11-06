/// A tracker's failure, as the panel shows it and as the next request waits for it.
public struct IssueError: Error, Equatable, Sendable, CustomStringConvertible {
    public let description: String
    public let retryAfter: Duration?

    public init(_ description: String, retryAfter: Duration? = nil) {
        self.description = description
        self.retryAfter = retryAfter
    }
}
