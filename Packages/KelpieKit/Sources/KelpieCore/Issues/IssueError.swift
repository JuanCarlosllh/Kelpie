/// A tracker's failure, as the panel shows it and as the next request waits for it.
public struct IssueError: Error, Equatable, Sendable, CustomStringConvertible {
    public let description: String
    public let retryAfter: Duration?
    /// The settings section that fixes it, when the tracker is not set up.
    public let settings: String?

    public init(_ description: String, retryAfter: Duration? = nil, settings: String? = nil) {
        self.description = description
        self.retryAfter = retryAfter
        self.settings = settings
    }
}
