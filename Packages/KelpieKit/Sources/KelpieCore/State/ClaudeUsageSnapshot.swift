import Foundation

public struct ClaudeUsageSnapshot: Codable, Sendable, Equatable {
    public let isShown: Bool
    public let usage: ClaudeUsage?
    public let updatedAt: Date?
    public let problem: String?
    /// The popover's own window while it shows.
    public let popover: Int?
    public let tab: UsageTab
    /// How many reads the history holds.
    public let samples: Int
    /// The projects and branches of the current week by tokens, once the Activity tab has read them.
    public let activity: [ClaudeActivity.Project]?

    public init(
        isShown: Bool, usage: ClaudeUsage?, updatedAt: Date?, problem: String?, popover: Int?,
        tab: UsageTab = .now, samples: Int = 0, activity: [ClaudeActivity.Project]? = nil,
    ) {
        self.isShown = isShown
        self.usage = usage
        self.updatedAt = updatedAt
        self.problem = problem
        self.popover = popover
        self.tab = tab
        self.samples = samples
        self.activity = activity
    }
}
