import Foundation
import KelpieCore

/// Reads an issue and its comments into the tracker-neutral `IssueDetails`.
public enum JiraDetailsReply {
    static let teamType = "com.atlassian.jira.plugin.system.customfieldtypes:atlassian-team"
    static let sprintType = "com.pyxis.greenhopper.jira:gh-sprint"
    fileprivate static let fieldIDsKey = CodingUserInfoKey(rawValue: "jiraFieldIDs")!

    public static func fieldIDs(from data: Data) throws(JiraError) -> JiraFieldIDs {
        let fields: [CatalogField] = try decode(data)
        let id = { (type: String) in fields.first { $0.schema?.custom == type }?.id }
        return JiraFieldIDs(team: id(teamType), sprint: id(sprintType))
    }

    public static func details(issue: Data, comments: Data, fields: JiraFieldIDs, site: String) throws(JiraError) -> IssueDetails {
        let item: Item = try decode(issue, fields: fields)
        let thread: Thread = try decode(comments)
        let page = browse(item.key, site: site)
        let reply = item.fields
        var details = IssueDetails(summary: IssueSummary(
            key: item.key,
            title: reply.summary,
            status: reply.status.status,
            typeName: reply.issuetype?.name,
            typeIcon: reply.issuetype?.iconUrl.flatMap(URL.init(string:)),
            url: page,
        ))
        details.priority = reply.priority?.name
        details.assignee = reply.assignee?.person
        details.reporter = reply.reporter?.person
        details.team = reply.team?.name
        details.sprint = (reply.sprints.first { $0.state == "active" } ?? reply.sprints.last)?.name
        details.labels = reply.labels
        details.components = reply.components.map(\.name)
        details.fixVersions = reply.fixVersions.map(\.name)
        details.dueDate = reply.duedate.flatMap { dayFormat.date(from: $0) }
        details.resolution = reply.resolution?.name
        details.created = reply.created.flatMap(timestamp)
        details.updated = reply.updated.flatMap(timestamp)
        details.description = reply.description.map { AtlassianDocument.markdown(of: $0, issue: page) } ?? ""
        details.parent = reply.parent?.summary(site: site)
        details.subtasks = reply.subtasks.map { $0.summary(site: site) }
        details.links = reply.issuelinks.compactMap { $0.relation(site: site) }
        details.comments = thread.comments.compactMap { comment in
            guard let created = timestamp(comment.created) else { return nil }
            return IssueComment(
                id: comment.id,
                author: comment.author?.person ?? IssuePerson(name: "Unknown", avatarURL: nil),
                body: comment.body.map { AtlassianDocument.markdown(of: $0, issue: page) } ?? "",
                created: created,
                updated: comment.updated.flatMap(timestamp),
                url: page.flatMap { URL(string: "\($0.absoluteString)?focusedCommentId=\(comment.id)") },
            )
        }
        let dropped = thread.entries.count - details.comments.count
        if dropped > 0 { Log.jira.error("\(dropped, privacy: .public) Jira comments could not be read and are not shown") }
        details.commentCount = max(thread.total ?? 0, details.comments.count)
        return details
    }

    static func browse(_ key: String, site: String) -> URL? {
        URL(string: "https://\(site)/browse/\(key)")
    }

    /// Only Atlassian's public avatar store and Gravatar, so an issue cannot make Kelpie load any other host.
    static func avatar(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https", let host = url.host()?.lowercased() else { return nil }
        let isAtlassian = host.wholeMatch(of: /avatar-management--avatars\.[a-z0-9-]+\.prod\.public\.atl-paas\.net/) != nil
        return isAtlassian || host == "secure.gravatar.com" ? url : nil
    }

    private static let stampFormat: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        return format
    }()

    private static let dayFormat: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private static func timestamp(_ text: String) -> Date? {
        stampFormat.date(from: text)
    }

    private static func decode<Value: Decodable>(_ data: Data, fields: JiraFieldIDs? = nil) throws(JiraError) -> Value {
        let decoder = JSONDecoder()
        if let fields { decoder.userInfo[fieldIDsKey] = fields }
        do {
            return try decoder.decode(Value.self, from: data)
        } catch {
            Log.jira.error("Jira's reply could not be decoded: \(String(describing: error), privacy: .private)")
            throw .invalidReply
        }
    }
}

private struct CatalogField: Decodable {
    struct Schema: Decodable {
        let custom: String?
    }

    let id: String
    let schema: Schema?
}

private struct Item: Decodable {
    let key: String
    let fields: Fields
}

private struct Named: Decodable {
    let name: String
}

private struct Sprint: Decodable {
    let name: String
    let state: String?
}

private struct StatusReply: Decodable {
    struct Category: Decodable {
        let key: String
    }

    let name: String
    let statusCategory: Category?

    var status: IssueStatus {
        IssueStatus(name: name, category: IssueStatusCategory(key: statusCategory?.key ?? ""))
    }
}

private struct TypeReply: Decodable {
    let name: String
    let iconUrl: String?
}

private struct User: Decodable {
    let displayName: String
    let avatarUrls: [String: String]?

    var person: IssuePerson {
        IssuePerson(name: displayName, avatarURL: JiraDetailsReply.avatar(avatarUrls?["48x48"]))
    }
}

private struct Linked: Decodable {
    struct Fields: Decodable {
        let summary: String
        let status: StatusReply
        let issuetype: TypeReply?
    }

    let key: String
    let fields: Fields

    func summary(site: String) -> IssueSummary {
        IssueSummary(
            key: key,
            title: fields.summary,
            status: fields.status.status,
            typeName: fields.issuetype?.name,
            typeIcon: fields.issuetype?.iconUrl.flatMap(URL.init(string:)),
            url: JiraDetailsReply.browse(key, site: site),
        )
    }
}

private struct Link: Decodable {
    struct Kind: Decodable {
        let inward: String
        let outward: String
    }

    let type: Kind
    let inwardIssue: Linked?
    let outwardIssue: Linked?

    func relation(site: String) -> IssueRelation? {
        if let outwardIssue { return IssueRelation(relation: type.outward, issue: outwardIssue.summary(site: site)) }
        if let inwardIssue { return IssueRelation(relation: type.inward, issue: inwardIssue.summary(site: site)) }
        return nil
    }
}

/// Skips an element that does not decode, so one odd subtask, link or document node never hides the rest.
struct Lenient<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }

    static func values<Key: CodingKey>(in container: KeyedDecodingContainer<Key>, forKey key: Key) -> [Value] {
        ((try? container.decodeIfPresent([Lenient].self, forKey: key)) ?? nil)?.compactMap(\.value) ?? []
    }
}

private struct Thread: Decodable {
    struct Comment: Decodable {
        let id: String
        let author: User?
        let body: AtlassianNode?
        let created: String
        let updated: String?
    }

    let total: Int?
    /// One odd comment is skipped, not the whole issue.
    let entries: [Lenient<Comment>]

    var comments: [Comment] { entries.compactMap(\.value) }

    enum CodingKeys: String, CodingKey {
        case total
        case entries = "comments"
    }
}

private struct Fields: Decodable {
    let summary: String
    let description: AtlassianNode?
    let status: StatusReply
    let issuetype: TypeReply?
    let priority: Named?
    let assignee: User?
    let reporter: User?
    let parent: Linked?
    let subtasks: [Linked]
    let issuelinks: [Link]
    let labels: [String]
    let components: [Named]
    let fixVersions: [Named]
    let duedate: String?
    let created: String?
    let updated: String?
    let resolution: Named?
    let team: Named?
    let sprints: [Sprint]

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ name: String) { stringValue = name }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue _: Int) { nil }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        func optional<Value: Decodable>(_ name: String) -> Value? {
            (try? container.decodeIfPresent(Value.self, forKey: Key(name))) ?? nil
        }
        func list<Value: Decodable>(_ name: String) -> [Value] {
            let items: [Lenient<Value>]? = optional(name)
            return items?.compactMap(\.value) ?? []
        }
        summary = try container.decode(String.self, forKey: Key("summary"))
        status = try container.decode(StatusReply.self, forKey: Key("status"))
        description = optional("description")
        issuetype = optional("issuetype")
        priority = optional("priority")
        assignee = optional("assignee")
        reporter = optional("reporter")
        parent = optional("parent")
        subtasks = list("subtasks")
        issuelinks = list("issuelinks")
        labels = optional("labels") ?? []
        components = list("components")
        fixVersions = list("fixVersions")
        duedate = optional("duedate")
        created = optional("created")
        updated = optional("updated")
        resolution = optional("resolution")
        let ids = decoder.userInfo[JiraDetailsReply.fieldIDsKey] as? JiraFieldIDs
        team = ids?.team.flatMap { optional($0) }
        sprints = ids?.sprint.map { list($0) } ?? []
    }
}
