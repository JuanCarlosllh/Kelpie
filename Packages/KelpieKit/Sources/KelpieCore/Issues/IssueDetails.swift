import Foundation

public struct IssueStatus: Codable, Equatable, Sendable {
    public let name: String
    public let category: IssueStatusCategory

    public init(name: String, category: IssueStatusCategory) {
        self.name = name
        self.category = category
    }
}

public struct IssuePerson: Codable, Equatable, Sendable {
    public let name: String
    public let avatarURL: URL?

    public init(name: String, avatarURL: URL?) {
        self.name = name
        self.avatarURL = avatarURL
    }
}

/// An issue as a row: the parent, a subtask, a linked issue, or the branch's issue before its details arrive.
public struct IssueSummary: Codable, Equatable, Sendable, Identifiable {
    public let key: String
    public let title: String
    public let status: IssueStatus
    public let typeName: String?
    public let typeIcon: URL?
    public let url: URL?

    public var id: String { key }

    public init(key: String, title: String, status: IssueStatus, typeName: String?, typeIcon: URL?, url: URL?) {
        self.key = key
        self.title = title
        self.status = status
        self.typeName = typeName
        self.typeIcon = typeIcon
        self.url = url
    }
}

public struct IssueRelation: Codable, Equatable, Sendable {
    /// How this issue relates to the other, such as "blocks" or "is blocked by".
    public let relation: String
    public let issue: IssueSummary

    public init(relation: String, issue: IssueSummary) {
        self.relation = relation
        self.issue = issue
    }
}

public struct IssueComment: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let author: IssuePerson
    /// Markdown, whatever the tracker stores.
    public let body: String
    public let created: Date
    public let updated: Date?
    public let url: URL?

    public init(id: String, author: IssuePerson, body: String, created: Date, updated: Date?, url: URL?) {
        self.id = id
        self.author = author
        self.body = body
        self.created = created
        self.updated = updated
        self.url = url
    }
}

/// Everything the Issue section shows, in terms every tracker can fill.
public struct IssueDetails: Codable, Equatable, Sendable {
    public var summary: IssueSummary
    public var priority: String?
    public var assignee: IssuePerson?
    public var reporter: IssuePerson?
    public var team: String?
    public var sprint: String?
    public var labels: [String] = []
    public var components: [String] = []
    public var fixVersions: [String] = []
    public var dueDate: Date?
    public var resolution: String?
    public var created: Date?
    public var updated: Date?
    /// Markdown; empty when the issue has none.
    public var description = ""
    public var parent: IssueSummary?
    public var subtasks: [IssueSummary] = []
    public var links: [IssueRelation] = []
    /// Newest first.
    public var comments: [IssueComment] = []
    /// All comments on the tracker, which can be more than `comments` holds.
    public var commentCount = 0

    public init(summary: IssueSummary) {
        self.summary = summary
    }
}
