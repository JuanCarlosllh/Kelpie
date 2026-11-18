import AppKit
import KelpieCore

/// A service that holds the issues branches name, such as Jira. Another tracker, such as GitHub Issues, conforms the same way.
@MainActor
protocol IssueTracking: AnyObject {
    /// Names the tracker in `IssueReference` and `state`.
    var id: String { get }
    /// Names the tracker to the user, as in "Open in Jira".
    var name: String { get }
    func branchIssue(_ branch: String) -> BranchIssue
    func details(of key: String) async throws(IssueError) -> IssueDetails
    func icon(at url: URL) -> NSImage?
    /// Issues that match a key or words of a summary, best match first, with their icons loaded.
    func search(_ text: String) async throws(IssueError) -> [IssueSuggestion]
}
