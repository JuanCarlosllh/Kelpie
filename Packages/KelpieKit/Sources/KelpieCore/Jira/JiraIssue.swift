import Foundation

public struct JiraIssue: Equatable, Sendable {
    public let key: JiraIssueKey
    public let summary: String
    public let typeName: String
    public let typeIcon: URL?
    public let status: String
    public let category: IssueStatusCategory

    public init(key: JiraIssueKey, summary: String, typeName: String, typeIcon: URL?, status: String, category: IssueStatusCategory) {
        self.key = key
        self.summary = summary
        self.typeName = typeName
        self.typeIcon = typeIcon
        self.status = status
        self.category = category
    }
}

public struct JiraCredentials: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let site: String
    public let email: String
    public let token: String

    public init(site: String, email: String, token: String) {
        self.site = site
        self.email = email
        self.token = token
    }

    public var description: String { "\(email) at \(site)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["site": site, "email": email]) }
}
