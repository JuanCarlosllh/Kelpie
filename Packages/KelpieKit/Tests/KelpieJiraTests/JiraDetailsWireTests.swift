import Foundation
import KelpieCore
@testable import KelpieJira
import Testing

struct JiraDetailsWireTests {
    private static let credentials = JiraCredentials(site: "acme.atlassian.net", email: "me@acme.com", token: "s3cret")
    private static let fields = JiraFieldIDs(team: "customfield_10001", sprint: "customfield_10010")

    private static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/\(name)"))
    }

    private static func details() throws -> IssueDetails {
        try JiraDetailsReply.details(issue: fixture("jira-issue.json"), comments: fixture("jira-comments.json"), fields: fields, site: "acme.atlassian.net")
    }

    private static func query(_ request: URLRequest) -> [String: String] {
        let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    @Test("the catalog gives the atlassian-team and sprint fields, not other fields named Team")
    func catalog() throws {
        let reply = Data(#"""
        [{"id":"customfield_10099","name":"QA Team","schema":{"type":"option","custom":"com.atlassian.jira.plugin.system.customfieldtypes:select"}},
         {"id":"summary","name":"Summary","schema":{"type":"string","system":"summary"}},
         {"id":"customfield_10010","name":"Sprint","schema":{"type":"array","custom":"com.pyxis.greenhopper.jira:gh-sprint"}},
         {"id":"customfield_10001","name":"Team","schema":{"type":"team","custom":"com.atlassian.jira.plugin.system.customfieldtypes:atlassian-team"}},
         {"id":"issuekey","name":"Key"}]
        """#.utf8)
        #expect(try JiraDetailsReply.fieldIDs(from: reply) == Self.fields)
    }

    @Test("a field ID that is not a custom field never reaches the query")
    func refusesOddFieldIDs() throws {
        let ids = JiraFieldIDs(team: "customfield_1&fields=*all", sprint: "summary")
        #expect(ids == JiraFieldIDs(team: nil, sprint: nil))
        let request = try JiraRequest.issue(#require(JiraIssueKey("ACME-12")), fields: ids, with: Self.credentials)
        #expect(Self.query(request)["fields"] == JiraRequest.detailFields.joined(separator: ","))
    }

    @Test("the issue and comment requests go to the site with the found fields, newest comments first")
    func requests() throws {
        let key = try #require(JiraIssueKey("ACME-12"))
        let issue = try JiraRequest.issue(key, fields: Self.fields, with: Self.credentials)
        #expect(issue.url?.host() == "acme.atlassian.net" && issue.url?.path() == "/rest/api/3/issue/ACME-12")
        #expect(Self.query(issue)["fields"]?.hasSuffix(",resolution,customfield_10001,customfield_10010") == true)
        #expect(issue.value(forHTTPHeaderField: "Authorization") == "Basic " + Data("me@acme.com:s3cret".utf8).base64EncodedString())
        let comments = try JiraRequest.comments(of: key, with: Self.credentials)
        #expect(comments.url?.path() == "/rest/api/3/issue/ACME-12/comment")
        #expect(Self.query(comments) == ["orderBy": "-created", "maxResults": "50"])
        let catalog = try JiraRequest.fieldCatalog(with: Self.credentials)
        #expect(catalog.url?.absoluteString == "https://acme.atlassian.net/rest/api/3/field")
        #expect(throws: JiraError.invalidSite) { try JiraRequest.comments(of: key, with: JiraCredentials(site: "evil.com/x?", email: "a", token: "b")) }
    }

    @Test("a recorded issue gives its people, team, active sprint and hierarchy")
    func recordedIssue() throws {
        let details = try Self.details()
        #expect(details.summary.key == "ACME-12" && details.summary.title == "Fix the sort order of shared lists")
        #expect(details.summary.status == IssueStatus(name: "In Validation", category: .done))
        #expect(details.summary.typeName == "Bug" && details.summary.url?.absoluteString == "https://acme.atlassian.net/browse/ACME-12")
        #expect(details.assignee?.name == "Person 1" && details.reporter?.name == "Person 2")
        #expect(details.assignee?.avatarURL?.host() == "avatar-management--avatars.us-west-2.prod.public.atl-paas.net")
        #expect(details.team == "Platform" && details.sprint == "Sprint 42" && details.priority == "Medium")
        #expect(details.labels == ["Shared_Lists", "Dashboards"] && details.components == ["Shared Lists", "Dashboards"])
        #expect(details.dueDate == Date(timeIntervalSince1970: 1_791_590_400))
        #expect(details.created == Date(timeIntervalSince1970: 1_791_397_408.126))
        #expect(details.parent?.key == "ACME-100" && details.subtasks.map(\.key) == ["ACME-201", "ACME-202", "ACME-203"])
        #expect(details.subtasks.first?.status.category == .done)
        #expect(details.links.map { "\($0.relation) \($0.issue.key)" } == ["relates to ACME-301", "blocks ACME-302"])
        #expect(details.description.contains("### "))
    }

    @Test("comments come newest first with permalinks, the total Jira holds, and only allowed avatars")
    func recordedComments() throws {
        let details = try Self.details()
        #expect(details.comments.map(\.id) == ["9001", "9002", "9003", "9004"])
        #expect(details.comments.first?.url?.absoluteString == "https://acme.atlassian.net/browse/ACME-12?focusedCommentId=9001")
        #expect(details.commentCount == 57)
        #expect(details.comments.last?.author.name == "Person 5" && details.comments.last?.author.avatarURL == nil)
        #expect(details.comments.allSatisfy { !$0.body.isEmpty })
    }

    @Test("an issue without a description, team or sprint still reads")
    func sparseIssue() throws {
        let issue = Data(#"""
        {"key":"ACME-3","fields":{"summary":"Bare","description":null,"status":{"name":"To Do","statusCategory":{"key":"new"}},
         "subtasks":[{"key":"ACME-4","fields":{"summary":"broken"}}],"customfield_10001":null}}
        """#.utf8)
        let details = try JiraDetailsReply.details(issue: issue, comments: Data(#"{"comments":[]}"#.utf8), fields: Self.fields, site: "acme.atlassian.net")
        #expect(details.description.isEmpty && details.team == nil && details.sprint == nil && details.assignee == nil)
        #expect(details.subtasks.isEmpty && details.summary.status.category == .toDo)
    }

    @Test("avatars load only from Atlassian's avatar store and Gravatar over https")
    func avatarHosts() {
        #expect(JiraDetailsReply.avatar("https://secure.gravatar.com/avatar/x") != nil)
        #expect(JiraDetailsReply.avatar("https://avatar-management--avatars.eu-central-1.prod.public.atl-paas.net/a/48") != nil)
        #expect(JiraDetailsReply.avatar("http://secure.gravatar.com/avatar/x") == nil)
        #expect(JiraDetailsReply.avatar("https://evil.atl-paas.net/a") == nil)
        #expect(JiraDetailsReply.avatar("https://acme.atlassian.net/secure/useravatar") == nil)
    }
}

private let attackSite = "acme.atlassian.net"
private let attackCredentials = JiraCredentials(site: attackSite, email: "dev@acme.example", token: "secret-token")
private let attackKey = JiraIssueKey("ACME-7")!

private func attackIssue(fields extra: String = "") -> Data {
    let base = """
    "summary": "Attack", "status": {"name": "To Do", "statusCategory": {"key": "new"}}
    """
    let tail = extra.isEmpty ? "" : ", \(extra)"
    return Data("{\"key\": \"ACME-7\", \"fields\": {\(base)\(tail)}}".utf8)
}

private func attackComments(_ comments: String, total: Int = 1) -> Data {
    Data("{\"total\": \(total), \"comments\": [\(comments)]}".utf8)
}

private func attackComment(id: String = "1", author: String = "{\"displayName\": \"Ann\"}", created: String = "2024-05-03T10:15:30.123+0100") -> String {
    """
    {"id": "\(id)", "author": \(author), "created": "\(created)",
     "body": {"type": "doc", "version": 1, "content": [{"type": "paragraph", "content": [{"type": "text", "text": "hello"}]}]}}
    """
}

private func attackRead(
    issue: Data = attackIssue(),
    comments: Data = attackComments(""),
    fields: JiraFieldIDs = JiraFieldIDs(team: nil, sprint: nil),
) throws -> IssueDetails {
    try JiraDetailsReply.details(issue: issue, comments: comments, fields: fields, site: attackSite)
}

private func attackQuery(_ request: URLRequest, _ name: String) -> String? {
    request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.first { $0.name == name }?.value
}

extension JiraDetailsWireTests {
    private static let hostileAvatars = [
        "https://secure.gravatar.com@evil.example/a.png",
        "https://secure.gravatar.com.evil.example/a.png",
        "http://secure.gravatar.com/a.png",
        "//secure.gravatar.com/a.png",
        "https://evil.example/secure.gravatar.com/a.png",
        "https://evil.example/?h=secure.gravatar.com",
        "https://avatar-management--avatars.us-west-2.prod.public.atl-paas.net.evil.example/a.png",
        "https://x.avatar-management--avatars.us-west-2.prod.public.atl-paas.net/a.png",
        "https://evil-avatar-management--avatars.us-west-2.prod.public.atl-paas.net/a.png",
        "https://avatar-management--avatars.us-west-2.prod.public.atl-paas.net@evil.example/a.png",
        "https://acme.atlassian.net/secure/useravatar?ownerId=x",
        "https://tracker.example/a.png",
        "file:///etc/passwd",
        "javascript:alert(1)",
        "",
    ]

    private func avatars(of avatarURL: String) throws -> (assignee: URL?, commenter: URL?) {
        let user = "{\"displayName\": \"Ann\", \"avatarUrls\": {\"48x48\": \"\(avatarURL)\"}}"
        let details = try attackRead(
            issue: attackIssue(fields: "\"assignee\": \(user)"),
            comments: attackComments(attackComment(author: user)),
        )
        return (details.assignee?.avatarURL, details.comments.first?.author.avatarURL)
    }

    // Catches: an issue's avatar URL pointing at an attacker host is loaded by the panel (tracking pixel, IP leak)
    @Test(arguments: hostileAvatars)
    func avatarOnAnotherHostIsDroppedForAssigneeAndCommenter(_ url: String) throws {
        let (assignee, commenter) = try avatars(of: url)
        #expect(assignee == nil)
        #expect(commenter == nil)
    }

    // Catches: only the 48x48 key is read, and a user with no sizes crashes or keeps a stale URL
    @Test
    func userWithoutAvatarSizesHasNoAvatar() throws {
        let details = try attackRead(issue: attackIssue(fields: "\"assignee\": {\"displayName\": \"Ann\"}"))
        #expect(details.assignee?.name == "Ann")
        #expect(details.assignee?.avatarURL == nil)
    }

    // Catches: the "+0100" offset is read as UTC, so every comment time is an hour off
    @Test(arguments: [
        ("2024-05-03T10:15:30.123+0100", 1_714_727_730.123),
        ("2024-05-03T10:15:30.123-0800", 1_714_760_130.123),
        ("2024-05-03T10:15:30.123+0530", 1_714_711_530.123),
        ("2024-05-03T09:15:30.123+0000", 1_714_727_730.123),
    ])
    func commentTimeHonoursTheOffsetJiraWrites(_ stamp: String, _ epoch: Double) throws {
        let details = try attackRead(comments: attackComments(attackComment(created: stamp)))
        let created = try #require(details.comments.first?.created)
        #expect(abs(created.timeIntervalSince1970 - epoch) < 0.001)
    }

    // Catches: issue created and updated use another parser than comments, so they drift or vanish
    @Test
    func issueCreatedAndUpdatedHonourTheOffset() throws {
        let details = try attackRead(issue: attackIssue(fields: "\"created\": \"2024-05-03T10:15:30.123+0100\", \"updated\": \"2024-05-03T10:15:30.123-0800\""))
        #expect(try abs(#require(details.created).timeIntervalSince1970 - 1_714_727_730.123) < 0.001)
        #expect(try abs(#require(details.updated).timeIntervalSince1970 - 1_714_760_130.123) < 0.001)
    }

    // Catches: a comment whose date Jira wrote in another valid ISO form is dropped while the count still says it exists
    @Test(arguments: ["2024-05-03T10:15:30.123+01:00", "2024-05-03T09:15:30.123Z"])
    func commentWithOddButValidTimestampIsStillListed(_ stamp: String) throws {
        let details = try attackRead(comments: attackComments(attackComment(id: "1", created: stamp), total: 1))
        #expect(details.comments.map(\.id) == ["1"])
    }

    // Catches: a comment of a deleted user (null author) crashes or hides the thread
    @Test
    func commentWithNullAuthorShowsAnUnknownAuthor() throws {
        let details = try attackRead(comments: attackComments(attackComment(author: "null")))
        #expect(details.comments.count == 1)
        #expect(details.comments.first?.author.avatarURL == nil)
    }

    // Catches: one odd subtask or link hides the whole issue instead of being skipped
    @Test
    func malformedSubtaskAndLinkAreSkippedAndTheRestKept() throws {
        let good = "{\"key\": \"ACME-8\", \"fields\": {\"summary\": \"Child\", \"status\": {\"name\": \"Done\", \"statusCategory\": {\"key\": \"done\"}}}}"
        let kind = "{\"inward\": \"is blocked by\", \"outward\": \"blocks\"}"
        let details = try attackRead(issue: attackIssue(fields: """
        "subtasks": [{"key": "ACME-9"}, \(good), 7, null],
        "issuelinks": [{"type": \(kind)}, {"type": \(kind), "outwardIssue": \(good)}, {"nonsense": true}]
        """))
        #expect(details.subtasks.map(\.key) == ["ACME-8"])
        #expect(details.links.map(\.relation) == ["blocks"])
        #expect(details.links.first?.issue.status.category == .done)
    }

    // Catches: a missing optional block (assignee, parent, description, labels all null) throws invalidReply
    @Test
    func nullOptionalFieldsReadAsEmpty() throws {
        let details =
            try attackRead(
                issue: attackIssue(
                    fields: "\"assignee\": null, \"parent\": null, \"description\": null, \"labels\": null, \"subtasks\": null, \"issuelinks\": null",
                ),
            )
        #expect(details.assignee == nil)
        #expect(details.parent == nil)
        #expect(details.description.isEmpty)
        #expect(details.labels.isEmpty)
        #expect(details.subtasks.isEmpty)
        #expect(details.links.isEmpty)
    }

    // Catches: a user without a displayName (assignee) hides the whole issue
    @Test
    func assigneeWithoutDisplayNameDoesNotHideTheIssue() throws {
        let details = try attackRead(issue: attackIssue(fields: "\"assignee\": {\"accountId\": \"557058:x\"}"))
        #expect(details.summary.title == "Attack")
        #expect(details.assignee == nil)
    }

    // Catches: a status with no category throws instead of reading as unknown
    @Test
    func statusWithoutCategoryReadsAsUnknown() throws {
        let issue = Data("{\"key\": \"ACME-7\", \"fields\": {\"summary\": \"S\", \"status\": {\"name\": \"Odd\"}}}".utf8)
        let details = try attackRead(issue: issue)
        #expect(details.summary.status.name == "Odd")
        #expect(details.summary.status.category == .unknown)
    }

    // Catches: the team name is read from a different field than the catalog's ID, or from a field of another shape
    @Test
    func teamAndSprintComeFromTheCatalogsFieldsOnly() throws {
        let fields = JiraFieldIDs(team: "customfield_10001", sprint: "customfield_10020")
        let details = try attackRead(
            issue: attackIssue(fields: """
            "customfield_10001": {"id": "uuid", "name": "Platform", "isVisible": true},
            "customfield_10002": {"id": "uuid2", "name": "Not the team"},
            "customfield_10020": [{"name": "Sprint 1", "state": "closed"}, {"name": "Sprint 2", "state": "active"}, {"name": "Sprint 3", "state": "future"}]
            """),
            fields: fields,
        )
        #expect(details.team == "Platform")
        #expect(details.sprint == "Sprint 2")
    }

    // Catches: without the catalog's IDs a stray customfield value still becomes the team
    @Test
    func noCatalogIDsMeansNoTeamAndNoSprint() throws {
        let details =
            try attackRead(
                issue: attackIssue(
                    fields: "\"customfield_10001\": {\"name\": \"Platform\"}, \"customfield_10020\": [{\"name\": \"S\", \"state\": \"active\"}]",
                ),
            )
        #expect(details.team == nil)
        #expect(details.sprint == nil)
    }

    // Catches: a team field that holds a plain string on another site type throws instead of showing no team
    @Test
    func teamFieldOfAnotherShapeReadsAsNoTeam() throws {
        let fields = JiraFieldIDs(team: "customfield_10001", sprint: "customfield_10020")
        let details = try attackRead(issue: attackIssue(fields: "\"customfield_10001\": \"Platform\", \"customfield_10020\": \"Sprint 1\""), fields: fields)
        #expect(details.summary.title == "Attack")
        #expect(details.team == nil)
        #expect(details.sprint == nil)
    }

    // Catches: a reply that is not an issue is mapped to anything but invalidReply
    @Test(arguments: ["", "[]", "null", "{}", "{\"key\": \"ACME-7\"}", "<html>login</html>"])
    func garbageIssueReplyIsInvalidReply(_ text: String) {
        #expect(throws: JiraError.invalidReply) {
            try attackRead(issue: Data(text.utf8))
        }
    }

    // Catches: a comments reply that is not a thread is accepted as an empty thread
    @Test(arguments: ["", "[]", "{}", "{\"comments\": 3}", "<html>login</html>"])
    func garbageCommentsReplyIsInvalidReply(_ text: String) {
        #expect(throws: JiraError.invalidReply) {
            try attackRead(comments: Data(text.utf8))
        }
    }

    // Catches: a field ID with a comma or ampersand reaches the query and adds fields or parameters
    @Test(arguments: [
        "customfield_10001&expand=names", "customfield_10001,summary", "customfield_", "CUSTOMFIELD_1", "customfield_1\n",
        " customfield_1", "customfield_１２", "customfield_1%26x", "customfield_1/../x", "summary", "", "customfield_-1", "customfield_1.5",
    ])
    func fieldIDOutsideTheCustomFieldShapeIsRefused(_ id: String) {
        let ids = JiraFieldIDs(team: id, sprint: id)
        #expect(ids.team == nil)
        #expect(ids.sprint == nil)
    }

    // Catches: a catalog entry with a hostile ID of the team type reaches the issue request
    @Test
    func catalogWithHostileIDsYieldsNoFieldsAndAKeptValidOne() throws {
        let catalog = """
        [{"id": "summary", "name": "Summary", "schema": {"type": "string", "system": "summary"}},
         {"id": "customfield_1&expand=names", "name": "Team", "schema": {"custom": "com.atlassian.jira.plugin.system.customfieldtypes:atlassian-team"}},
         {"id": "customfield_10020", "name": "Sprint", "schema": {"type": "array", "custom": "com.pyxis.greenhopper.jira:gh-sprint"}}]
        """
        let ids = try JiraDetailsReply.fieldIDs(from: Data(catalog.utf8))
        #expect(ids.team == nil)
        #expect(ids.sprint == "customfield_10020")
        let request = try JiraRequest.issue(attackKey, fields: ids, with: attackCredentials)
        #expect(attackQuery(request, "fields")?.contains("expand") == false)
    }

    // Catches: a site that has no team field (no match in the catalog) makes the catalog read throw
    @Test
    func catalogWithoutTeamOrSprintGivesNoIDs() throws {
        let catalog = "[{\"id\": \"summary\", \"name\": \"Summary\"}, {\"id\": \"customfield_1\", \"schema\": {\"custom\": \"x:textfield\"}}]"
        let ids = try JiraDetailsReply.fieldIDs(from: Data(catalog.utf8))
        #expect(ids == JiraFieldIDs(team: nil, sprint: nil))
    }

    // Catches: a hostile site reaches a new request builder, so credentials go to another host
    @Test(arguments: [
        "evil.example/x", "evil.example:8443", "user:pw@evil.example", "evil.example?x=1", "evil.example#", "", " acme.atlassian.net",
        "acme.atlassian.net\n", "a b", "[::1]", "evil.example\\@acme.atlassian.net", "acme.atlassian.net.", "-acme.example", "ex\u{0}ample.com",
    ])
    func newRequestsRefuseASiteThatIsNotABareHost(_ site: String) {
        let credentials = JiraCredentials(site: site, email: "dev@acme.example", token: "secret-token")
        #expect(throws: JiraError.invalidSite) { try JiraRequest.fieldCatalog(with: credentials) }
        #expect(throws: JiraError.invalidSite) { try JiraRequest.issue(attackKey, fields: JiraFieldIDs(team: nil, sprint: nil), with: credentials) }
        #expect(throws: JiraError.invalidSite) { try JiraRequest.comments(of: attackKey, with: credentials) }
    }

    // Catches: a new request goes out over http or to a host other than the site, or without the credentials the site needs
    @Test
    func newRequestsGoToTheSiteOverHTTPSWithBasicAuthOnly() throws {
        let ids = JiraFieldIDs(team: "customfield_10001", sprint: "customfield_10020")
        let requests = try [
            JiraRequest.fieldCatalog(with: attackCredentials),
            JiraRequest.issue(attackKey, fields: ids, with: attackCredentials),
            JiraRequest.comments(of: attackKey, with: attackCredentials),
        ]
        for request in requests {
            let url = try #require(request.url)
            #expect(url.scheme == "https")
            #expect(url.host() == attackSite)
            #expect(url.port == nil)
            #expect(url.user == nil)
            #expect(request.httpMethod == "GET")
            let expected = "Basic " + Data("dev@acme.example:secret-token".utf8).base64EncodedString()
            #expect(request.value(forHTTPHeaderField: "Authorization") == expected)
            #expect(!url.absoluteString.contains("secret-token"))
        }
        #expect(requests[0].url?.path == "/rest/api/3/field")
        #expect(requests[1].url?.path == "/rest/api/3/issue/ACME-7")
    }
}
