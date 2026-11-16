import Foundation
import KelpieCore
@testable import KelpieJira
import Testing

struct JiraPickerWireTests {
    private static let credentials = JiraCredentials(site: "acme.atlassian.net", email: "me@acme.com", token: "s3cret")

    private static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/\(name)"))
    }

    // Catches: a wrong path, method or header, or a search that leaves out subtasks
    @Test func thePickerIsAskedOnTheSiteWithTheTextAndSubtasks() throws {
        let request = try JiraRequest.picker("login", with: Self.credentials)

        let url = try #require(request.url)
        #expect(url.scheme == "https")
        #expect(url.host() == "acme.atlassian.net")
        #expect(url.path() == "/rest/api/3/issue/picker")
        #expect(request.httpMethod == "GET")
        #expect(request.httpBody == nil)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic bWVAYWNtZS5jb206czNjcmV0")
        #expect(request.timeoutInterval == 15)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value) }) == [
            "query": "login", "showSubTasks": "true", "showSubTaskParent": "true",
        ])
    }

    // Catches: a plus read as a space, or an ampersand that adds a parameter of the user's choosing
    @Test func theTextIsEncodedSoItCannotAddParameters() throws {
        let request = try JiraRequest.picker("a+b&currentJQL=x#y z/é", with: Self.credentials)

        let query = try #require(request.url?.query(percentEncoded: true))
        #expect(query.hasPrefix("query=a%2Bb%26currentJQL%3Dx%23y%20z%2F%C3%A9&"))
        let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(items.filter { $0.name == "currentJQL" }.isEmpty)
    }

    // Catches: a site that is not a bare host gets the token
    @Test(arguments: ["https://acme.atlassian.net", "acme.atlassian.net/evil", "evil.example#@acme.atlassian.net", "acme.atlassian.net:8443", ""])
    func aSiteThatIsNotABareHostBuildsNoSearch(_ site: String) {
        #expect(throws: JiraError.invalidSite) {
            try JiraRequest.picker("login", with: JiraCredentials(site: site, email: "a@b.c", token: "t"))
        }
    }

    // Catches: an issue listed twice, a key Jira cannot have, or the order Jira ranked them in lost
    @Test func theReplyGivesEachKeyOnceInJirasOrder() throws {
        let keys = try JiraReply.pickedKeys(from: Self.fixture("jira-picker.json"))

        #expect(keys.map(\.rawValue) == ["EX-2", "EX-1", "OPS-9"])
    }

    // Catches: a long reply sent whole to the bulk fetch and drawn as an endless list
    @Test func theReplyIsCutToTheSearchLimit() throws {
        let issues = (1 ... 30).map { #"{"key":"EX-\#($0)","summaryText":"x"}"# }.joined(separator: ",")
        let keys = try JiraReply.pickedKeys(from: Data(#"{"sections":[{"issues":[\#(issues)]}]}"#.utf8))

        #expect(keys.count == JiraRequest.searchLimit)
        #expect(keys.first?.rawValue == "EX-1")
    }

    // Catches: a captive portal or an error body read as no matches, which hides why nothing shows
    @Test(arguments: ["<html>Sign in</html>", "{}", "[]", "null", #"{"sections":"x"}"#])
    func aBodyThatIsNotAPickerReplyIsInvalid(_ body: String) {
        #expect(throws: JiraError.invalidReply) { try JiraReply.pickedKeys(from: Data(body.utf8)) }
    }
}
