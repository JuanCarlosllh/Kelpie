import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitHubItemsWireTests {
    private static let numbers = [
        GitHubNumber(owner: "acme", repository: "kelpie", number: 412),
        GitHubNumber(owner: "acme", repository: "kelpie", number: 413),
        GitHubNumber(owner: "acme", repository: "kelpie", number: 7),
        GitHubNumber(owner: "acme", repository: "secret", number: 1),
    ]

    /// In the shape `gh api graphql` answers, with an alias GitHub could not resolve beside the others.
    private static let reply = #"""
    {"data":{
    "r0":{"issueOrPullRequest":{"__typename":"PullRequest","title":"Add link chips","state":"MERGED","isDraft":false,
    "updatedAt":"2026-11-20T10:00:00Z","author":{"login":"alice"},
    "commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"SUCCESS"}}}]}}},
    "r1":{"issueOrPullRequest":{"__typename":"PullRequest","title":"Try a draft","state":"OPEN","isDraft":true,
    "updatedAt":"2026-11-21T10:00:00Z","author":null,"commits":{"nodes":[{"commit":{"statusCheckRollup":null}}]}}},
    "r2":{"issueOrPullRequest":{"__typename":"Issue","title":"Chips look flat","state":"CLOSED",
    "updatedAt":"2026-11-22T10:00:00Z","author":{"login":"bob"}}},
    "r3":null},
    "errors":[{"type":"NOT_FOUND","path":["r3"],"message":"Could not resolve to a Repository with the name 'acme/secret'."}]}
    """#

    @Test func eachResolvedAliasBecomesAnItemAndAFailedOneIsLeftOut() throws {
        let items = try GitHubItemResponse.decode(Self.reply, numbers: Self.numbers)

        #expect(items.count == 3)
        #expect(items[Self.numbers[0]] == GitHubItem(
            kind: .pullRequest, title: "Add link chips", state: .merged, author: "alice",
            updated: Date(timeIntervalSince1970: 1_795_168_800), checks: .passed,
        ))
        #expect(items[Self.numbers[1]]?.state == .draft)
        #expect(items[Self.numbers[1]]?.checks == nil)
        #expect(items[Self.numbers[2]]?.kind == .issue)
        #expect(items[Self.numbers[2]]?.state == .closed)
        #expect(items[Self.numbers[3]] == nil)
    }

    @Test func aReplyWithoutDataFails() {
        #expect(throws: PullRequestError.failed) { try GitHubItemResponse.decode(#"{"errors":[{"message":"Bad credentials"}]}"#, numbers: Self.numbers) }
    }

    @Test func theNamesRideAsStringVariablesAndTheNumbersInTheQuery() {
        let arguments = GitHubItemQuery.arguments(Array(Self.numbers.prefix(2)))

        #expect(arguments.prefix(2) == ["api", "graphql"])
        #expect(arguments.contains("o0=acme") && arguments.contains("n1=kelpie"))
        let query = arguments.first { $0.hasPrefix("query=") } ?? ""
        #expect(query.contains("r0: repository(owner: $o0, name: $n0) { issueOrPullRequest(number: 412)"))
        #expect(query.contains("issueOrPullRequest(number: 413)"))
    }
}
