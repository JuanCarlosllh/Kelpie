import Foundation
import KelpieCore
@testable import KelpieJira
import Testing

struct JiraWireTests {
    private static let credentials = JiraCredentials(site: "acme.atlassian.net", email: "me@acme.com", token: "s3cret")

    private static func key(_ text: String) -> JiraIssueKey {
        guard let key = JiraIssueKey(text) else { fatalError("bad key \(text)") }
        return key
    }

    private static func keys(_ count: Int) -> [JiraIssueKey] {
        (0 ..< count).map { key("EX-\($0 + 1)") }
    }

    private static func response(_ status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
        guard let url = URL(string: "https://acme.atlassian.net/x"),
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)
        else { fatalError("bad response") }
        return response
    }

    /// Reply shape from Atlassian's REST v3 OpenAPI examples (bulkfetch, issue link).
    private static let recorded = #"""
    {"expand":"schema,names","issueErrors":[],"issues":[
    {"expand":"","id":"10002","key":"EX-1","self":"https://your-domain.atlassian.net/rest/api/3/issue/10002",
    "fields":{"summary":"My first example issue",
    "issuetype":{"avatarId":10002,"description":"A problem with the software.","hierarchyLevel":0,
    "iconUrl":"https://your-domain.atlassian.net/secure/viewavatar?size=xsmall&avatarId=10316&avatarType=issuetype",
    "id":"1","name":"Bug","self":"https://your-domain.atlassian.net/rest/api/3/issueType/1","subtask":false},
    "status":{"description":"The issue is closed.","iconUrl":"https://your-domain.atlassian.net/images/icons/closed.gif",
    "id":"5","name":"Closed","self":"https://your-domain.atlassian.net/rest/api/3/status/5",
    "statusCategory":{"colorName":"green","id":9,"key":"completed","self":"https://your-domain.atlassian.net/rest/api/3/statuscategory/9"}}}},
    {"expand":"","id":"10005","key":"EX-2","self":"https://your-domain.atlassian.net/rest/api/3/issue/10003",
    "fields":{"summary":"My second example issue é世界",
    "issuetype":{"avatarId":1,"description":"A task that needs to be done.","hierarchyLevel":0,
    "iconUrl":"https://your-domain.atlassian.net/secure/viewavatar?size=xsmall&avatarId=10299&avatarType=issuetype",
    "id":"3","name":"Task","self":"https://your-domain.atlassian.net/rest/api/3/issueType/3","subtask":false},
    "status":{"description":"The issue is currently being worked on.","iconUrl":"https://your-domain.atlassian.net/images/icons/progress.gif",
    "id":"10000","name":"In Progress","self":"https://your-domain.atlassian.net/rest/api/3/status/10000",
    "statusCategory":{"colorName":"yellow","id":4,"key":"indeterminate","name":"In Progress",
    "self":"https://your-domain.atlassian.net/rest/api/3/statuscategory/4"}}}},
    {"expand":"","id":"10005","key":"EX-4","self":"https://your-domain.atlassian.net/rest/api/3/issue/10005",
    "fields":{"summary":"My fourth example issue",
    "issuetype":{"id":"3","name":"Task","subtask":false},
    "status":{"id":"1","name":"Open","statusCategory":{"id":2,"key":"new"}}}}]}
    """#

    @Test("a wrong URL, method, header or field list would send credentials or a query Jira refuses")
    func bulkFetchRequest() throws {
        let request = try JiraRequest.bulkFetch([Self.key("EX-1"), Self.key("EX-2")], with: Self.credentials)
        #expect(request.url?.absoluteString == "https://acme.atlassian.net/rest/api/3/issue/bulkfetch")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic bWVAYWNtZS5jb206czNjcmV0")
        #expect(request.timeoutInterval == 15)
        let body = try #require(request.httpBody)
        let object = try #require(try JSONSerialization.jsonObject(with: body) as? [String: [String]])
        #expect(object["issueIdsOrKeys"] == ["EX-1", "EX-2"])
        #expect(object["fields"] == ["summary", "issuetype", "status"])
        #expect(object.count == 2)
    }

    @Test("an off-by-one in chunking would send 101 keys, which Jira rejects, or drop the last key")
    func chunking() {
        #expect(JiraRequest.chunks([]).isEmpty)
        #expect(JiraRequest.chunks(Self.keys(100)).map(\.count) == [100])
        #expect(JiraRequest.chunks(Self.keys(101)).map(\.count) == [100, 1])
        #expect(JiraRequest.chunks(Self.keys(250)).map(\.count) == [100, 100, 50])
        #expect(JiraRequest.chunks(Self.keys(250)).flatMap(\.self) == Self.keys(250))
    }

    @Test("keying by a position or trusting the reply's extra issues would show another issue's summary")
    func decodesKeyedByRequestedKey() throws {
        let asked = ["EX-1", "EX-2", "EX-3", "EX-4"].map(Self.key)
        let issues = try JiraReply.issues(from: Data(Self.recorded.utf8), asked: asked)
        #expect(issues.count == 3)
        #expect(issues[Self.key("EX-3")] == nil)
        let bug = try #require(issues[Self.key("EX-1")])
        #expect(bug.summary == "My first example issue")
        #expect(bug.typeName == "Bug")
        #expect(bug.status == "Closed")
        #expect(bug.typeIcon?.absoluteString == "https://your-domain.atlassian.net/secure/viewavatar?size=xsmall&avatarId=10316&avatarType=issuetype")
        #expect(bug.category == .unknown)
        let task = try #require(issues[Self.key("EX-2")])
        #expect(task.category == .inProgress)
        #expect(task.summary == "My second example issue é世界")
        let open = try #require(issues[Self.key("EX-4")])
        #expect(open.typeIcon == nil)
        #expect(open.category == .toDo)
    }

    @Test("keeping an unasked issue would let a reply inject rows nobody requested")
    func dropsUnaskedIssues() throws {
        let issues = try JiraReply.issues(from: Data(Self.recorded.utf8), asked: [Self.key("EX-2")])
        #expect(Array(issues.keys) == [Self.key("EX-2")])
    }

    @Test("garbage must surface as invalidReply, not an empty result that hides every issue")
    func garbageIsInvalid() {
        for text in ["not json", "{}", #"{"issues":[{"key":"EX-1"}]}"#, #"{"issues":[{"key":"nope","fields":{}}]}"#] {
            #expect(throws: JiraError.invalidReply) {
                try JiraReply.issues(from: Data(text.utf8), asked: [Self.key("EX-1")])
            }
        }
    }

    @Test("a wrong status mapping would show the wrong banner or retry at the wrong time")
    func statusMapping() {
        func outcome(_ status: Int, _ headers: [String: String] = [:]) -> JiraError? {
            do {
                try JiraReply.check(Self.response(status, headers: headers))
                return nil
            } catch {
                return error
            }
        }
        #expect(outcome(200) == nil)
        #expect(outcome(401) == .notAuthenticated)
        #expect(outcome(403) == .forbidden)
        #expect(outcome(429, ["Retry-After": "30"]) == .rateLimited(retryAfter: .seconds(30)))
        #expect(outcome(429, ["Retry-After": "0"]) == .rateLimited(retryAfter: .seconds(1)))
        #expect(outcome(429, ["Retry-After": "99999"]) == .rateLimited(retryAfter: .seconds(600)))
        #expect(outcome(429) == .rateLimited(retryAfter: nil))
        #expect(outcome(429, ["Retry-After": "soon"]) == .rateLimited(retryAfter: nil))
        #expect(outcome(400) == .failed(status: 400))
        #expect(outcome(500) == .failed(status: 500))
        #expect(outcome(503) == .failed(status: 503))
    }

    @Test("sending the token to another host or over http would leak it")
    func iconRequestRefusals() throws {
        for text in ["https://evil.example.com/a.png", "http://acme.atlassian.net/a.png", "https://acme.atlassian.net.evil.com/a.png"] {
            let url = try #require(URL(string: text))
            #expect(throws: JiraError.foreignHost) { try JiraRequest.icon(at: url, with: Self.credentials) }
        }
        let own = try #require(URL(string: "https://ACME.atlassian.net/secure/viewavatar?size=xsmall"))
        let request = try JiraRequest.icon(at: own, with: Self.credentials)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic bWVAYWNtZS5jb206czNjcmV0")
    }

    @Test("an HTML login page or a huge body served as an icon would reach the image decoder")
    func iconReplyRefusals() throws {
        let small = Data(repeating: 1, count: 1000)
        let html = Self.response(200, headers: ["Content-Type": "text/html"])
        #expect(throws: JiraError.invalidReply) { try JiraReply.icon(from: small, response: html) }
        let png = Self.response(200, headers: ["Content-Type": "image/png"])
        #expect(throws: JiraError.invalidReply) { try JiraReply.icon(from: Data(count: JiraReply.iconLimit + 1), response: png) }
        let declared = Self.response(200, headers: ["Content-Type": "image/png", "Content-Length": "\(JiraReply.iconLimit + 1)"])
        #expect(throws: JiraError.invalidReply) { try JiraReply.icon(from: small, response: declared) }
        let forbidden = Self.response(403, headers: ["Content-Type": "image/png"])
        #expect(throws: JiraError.forbidden) { try JiraReply.icon(from: small, response: forbidden) }
        let svg = Self.response(200, headers: ["Content-Type": "image/svg+xml"])
        #expect(try JiraReply.icon(from: small, response: svg) == small)
        let exact = Data(count: JiraReply.iconLimit)
        #expect(try JiraReply.icon(from: exact, response: png) == exact)
    }
}

extension JiraWireTests {
    // Catches: a site that is not a bare host falls back to a file URL instead of failing closed
    @Test(
        "a site that is not a bare host builds no request",
        arguments: [
            "https://acme.atlassian.net",
            "acme.atlassian.net/evil",
            "acme.atlassian.net?x=1",
            "evil.example#@acme.atlassian.net",
            "",
            "acme.atlassian.net:8443",
        ],
    )
    func hostileSiteBuildsNoRequest(_ badSite: String) {
        #expect(throws: JiraError.invalidSite) {
            try JiraRequest.bulkFetch([Self.key("EX-1")], with: JiraCredentials(site: badSite, email: "a@b.c", token: "t"))
        }
    }

    // Catches: a non-ASCII email or a colon in the token is encoded with the wrong charset or split at the wrong colon
    @Test("Basic authorization encodes email:token as UTF-8")
    func unicodeAuthorization() throws {
        let credentials = JiraCredentials(site: "acme.atlassian.net", email: "jürgen@acme.io", token: "to:ken")
        let request = try JiraRequest.bulkFetch([Self.key("EX-1")], with: credentials)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic " + Data("jürgen@acme.io:to:ken".utf8).base64EncodedString())
    }

    // Catches: an icon URL whose real host is not the site still gets the Authorization header
    @Test(
        "icon URLs that only look like the site are refused",
        arguments: [
            "https://acme.atlassian.net@evil.example/i.png",
            "https://evil.example/acme.atlassian.net/i.png",
            "https://evil.example?@acme.atlassian.net/i.png",
            "https://evil.example#@acme.atlassian.net/i.png",
            "ftp://acme.atlassian.net/i.png",
            "//acme.atlassian.net/i.png",
            "https://xacme.atlassian.net/i.png",
        ],
    )
    func lookalikeIconHostsAreRefused(_ text: String) throws {
        let url = try #require(URL(string: text))
        #expect(throws: JiraError.foreignHost) { try JiraRequest.icon(at: url, with: Self.credentials) }
    }

    // Catches: host comparison is case sensitive on the site setting, so every icon of a site typed with capitals is refused
    @Test("an icon on the site is accepted whatever the case of the scheme, the host and the configured site")
    func siteIconCaseInsensitive() throws {
        let url = try #require(URL(string: "HTTPS://ACME.Atlassian.NET/rest/api/2/universal_avatar/view/type/issuetype/avatar/1"))
        let credentials = JiraCredentials(site: "Acme.Atlassian.net", email: "a@b.c", token: "t")
        let request = try JiraRequest.icon(at: url, with: credentials)
        #expect(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
    }

    // Catches: an icon URL on another port of the site host receives the credentials
    @Test("an icon on another port of the site is refused")
    func iconOnAnotherPortIsRefused() throws {
        let url = try #require(URL(string: "https://acme.atlassian.net:8443/avatar.svg"))
        #expect(throws: JiraError.foreignHost) {
            try JiraRequest.icon(at: url, with: JiraCredentials(site: "acme.atlassian.net", email: "a@b.c", token: "t"))
        }
    }

    // Catches: the redirect guard lives only on a method of JiraCloud that the session never calls
    @Test(
        "the delegate installed on the session refuses a redirect to another host",
        arguments: [
            "https://evil.example/steal",
            "https://acme.atlassian.net.evil.example/steal",
            "https://acme.atlassian.net@evil.example/steal",
            "https://evil.example/acme.atlassian.net",
            "http://acme.atlassian.net/rest/api/3/other",
            "https://acme.atlassian.net:8443/rest/api/3/other",
        ],
    )
    func installedDelegateRefusesForeignRedirect(_ target: String) async throws {
        let outcome = try await installedDelegateAnswer(toRedirectTo: target)
        #expect(outcome == nil)
    }

    // Catches: the installed guard refuses every redirect, so a Jira that bounces inside its own host never answers
    @Test("the delegate installed on the session follows a redirect inside the site")
    func installedDelegateFollowsSameHostRedirect() async throws {
        let outcome = try await installedDelegateAnswer(toRedirectTo: "https://ACME.atlassian.net/rest/api/3/other")
        #expect(outcome?.url?.path == "/rest/api/3/other")
    }

    // Catches: a session that caches or stores cookies, or that waits for a trickling reply for days
    @Test("the session keeps no cache or cookies and bounds the whole transfer")
    func sessionKeepsNothing() throws {
        let configuration = try Self.installedSession(JiraCloud()).configuration
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.identifier == nil)
        #expect(configuration.timeoutIntervalForRequest == 15)
        #expect(configuration.timeoutIntervalForResource <= 120)
    }

    // Catches: a Retry-After outside 1 to 600 reaches the refresh policy unclamped, or loses its sign or padding
    @Test(
        "Retry-After is clamped to 1 to 600 seconds",
        arguments: [("-5", 1), ("601", 600), (" 30 ", 30), ("99999999999999999999", 600)],
    )
    func retryAfterClamped(_ header: String, _ seconds: Int) {
        #expect(throws: JiraError.rateLimited(retryAfter: .seconds(seconds))) {
            try JiraReply.check(Self.response(429, headers: ["Retry-After": header]))
        }
    }

    // Catches: a Retry-After date becomes a zero or negative wait
    @Test("a 429 with an HTTP-date Retry-After names no wait")
    func retryAfterDate() {
        #expect(throws: JiraError.rateLimited(retryAfter: nil)) {
            try JiraReply.check(Self.response(429, headers: ["Retry-After": "Wed, 21 Oct 2026 07:28:00 GMT"]))
        }
    }

    // Catches: a 3xx that the redirect guard returned reads as success and its body is decoded
    @Test("a refused redirect reads as a failure, not as a reply", arguments: [301, 302, 303, 307, 308, 304])
    func refusedRedirectIsFailure(_ status: Int) {
        #expect(throws: JiraError.failed(status: status)) { try JiraReply.check(Self.response(status)) }
    }

    // Catches: a hostile or captive-portal body crashes the decoder or reads as an empty result
    @Test(
        "bodies that are not a bulkfetch reply read as invalid",
        arguments: [
            "<html><body>Sign in to the Wi-Fi</body></html>",
            "[]",
            "null",
            "",
            #"{"issues":"nope"}"#,
            String(repeating: "[", count: 100_000),
        ],
    )
    func hostileBody(_ body: String) {
        #expect(throws: JiraError.invalidReply) { try JiraReply.issues(from: Data(body.utf8), asked: [Self.key("EX-1")]) }
    }

    // Catches: a missing or parameterised Content-Type passes or fails as an image the wrong way
    @Test("an icon without a content type is refused and an svg with a charset is accepted")
    func iconContentTypes() throws {
        #expect(throws: JiraError.invalidReply) { try JiraReply.icon(from: Data([1, 2, 3]), response: Self.response(200)) }
        #expect(throws: JiraError.invalidReply) {
            try JiraReply.icon(from: Data([1]), response: Self.response(200, headers: ["Content-Type": "xml/image/png"]))
        }
        let data = Data("<svg/>".utf8)
        let svg = Self.response(200, headers: ["Content-Type": "IMAGE/SVG+XML; charset=utf-8"])
        #expect(try JiraReply.icon(from: data, response: svg) == data)
    }

    private static func installedSession(_ cloud: JiraCloud) throws -> URLSession {
        try #require(Mirror(reflecting: cloud).children.first { $0.label == "session" }?.value as? URLSession)
    }

    private func installedDelegateAnswer(toRedirectTo target: String) async throws -> URLRequest? {
        let session = try Self.installedSession(JiraCloud())
        let delegate = try #require(session.delegate as? any URLSessionTaskDelegate)
        let original = try URLRequest(url: #require(URL(string: "https://acme.atlassian.net/rest/api/3/issue/bulkfetch")))
        let task = session.dataTask(with: original)
        var next = try URLRequest(url: #require(URL(string: target)))
        next.setValue("Basic secret", forHTTPHeaderField: "Authorization")
        let redirect = Self.response(302, headers: ["Location": target])
        let outcome: URLRequest? = await withCheckedContinuation { continuation in
            delegate.urlSession?(session, task: task, willPerformHTTPRedirection: redirect, newRequest: next) { continuation.resume(returning: $0) }
        }
        task.cancel()
        session.invalidateAndCancel()
        return outcome
    }
}
