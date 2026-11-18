/// The user knows a worker by the issue it works on, or by its branch when it has none.
public struct WorkerTitle: Equatable, Sendable {
    public struct Issue: Equatable, Sendable {
        public let key: String
        public let summary: String

        public init(key: String, summary: String) {
            self.key = key
            self.summary = summary
        }
    }

    public let lead: String
    public let summary: String?
    /// Nil when the branch already leads.
    public let branch: String?

    public init(branch: String, issue: Issue?) {
        guard let issue else {
            lead = branch
            summary = nil
            self.branch = nil
            return
        }
        lead = issue.key
        let trimmed = issue.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        summary = trimmed.isEmpty ? nil : trimmed
        self.branch = branch
    }

    public var spoken: String {
        [lead, summary, branch].compactMap(\.self).joined(separator: ", ")
    }
}
