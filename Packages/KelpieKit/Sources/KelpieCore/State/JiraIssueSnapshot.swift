import Foundation

public struct JiraIssueSnapshot: Codable, Sendable, Equatable {
    public let key: String
    public let summary: String
    public let type: String
    public let status: String
    public let statusCategory: IssueStatusCategory
    public let url: URL?

    public init(_ issue: JiraIssue, url: URL?) {
        key = issue.key.rawValue
        summary = issue.summary
        type = issue.typeName
        status = issue.status
        statusCategory = issue.category
        self.url = url
    }
}
