import Foundation

public protocol JiraIssueFinding: Sendable {
    /// Keys that do not exist or that the user cannot see are absent from the result.
    func issues(for keys: [JiraIssueKey], with credentials: JiraCredentials) async throws(JiraError) -> [JiraIssueKey: JiraIssue]
    func icon(at url: URL, with credentials: JiraCredentials) async throws(JiraError) -> Data
    /// The site's own IDs of the fields that vary between sites.
    func fieldIDs(with credentials: JiraCredentials) async throws(JiraError) -> JiraFieldIDs
    func details(of key: JiraIssueKey, fields: JiraFieldIDs, with credentials: JiraCredentials) async throws(JiraError) -> IssueDetails
    /// Issues whose key or summary matches the text, best match first.
    func search(_ text: String, with credentials: JiraCredentials) async throws(JiraError) -> [JiraIssue]
}

public struct JiraFieldIDs: Equatable, Sendable {
    public let team: String?
    public let sprint: String?

    public init(team: String?, sprint: String?) {
        self.team = team.flatMap { Self.isCustomField($0) ? $0 : nil }
        self.sprint = sprint.flatMap { Self.isCustomField($0) ? $0 : nil }
    }

    /// The IDs go into a query, so only the shape Jira gives custom fields is kept.
    public static func isCustomField(_ id: String) -> Bool {
        id.wholeMatch(of: /customfield_[0-9]+/) != nil
    }
}

public enum JiraError: Error, Equatable, Sendable, CustomStringConvertible {
    case notAuthenticated
    case forbidden
    case rateLimited(retryAfter: Duration?)
    case unreachable
    case timedOut
    case invalidReply
    case failed(status: Int)
    case foreignHost
    case invalidSite

    public var description: String {
        switch self {
        case .notAuthenticated: "Jira refused the email and token, the token may have expired"
        case .forbidden: "Jira refused access, check the site's IP allowlist or sign in to Jira in the browser once"
        case .rateLimited: "Jira asked Kelpie to slow down"
        case .unreachable: "Jira could not be reached"
        case .timedOut: "Jira did not answer in time"
        case .invalidReply: "Jira's reply could not be read, see scripts/logs.sh"
        case let .failed(status): "Jira answered with status \(status), see scripts/logs.sh"
        case .foreignHost: "Kelpie sends Jira credentials only to the site"
        case .invalidSite: "the Jira site must be a host name such as acme.atlassian.net"
        }
    }
}
