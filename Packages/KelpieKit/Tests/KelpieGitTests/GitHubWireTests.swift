import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitHubWireTests {
    /// Recorded from `gh api graphql` against acme/status-tray on 2026-10-31.
    private static let recorded = #"""
    {"data":{"repository":{"b0":{"nodes":[{"id":"PR_kwDOAAAAAA8AAAABAAAAAA","number":1,
    "title":":sparkles: add a side panel mode",
    "url":"https://github.com/acme/status-tray/pull/1","state":"MERGED","isDraft":false,"updatedAt":"2026-10-14T11:34:05Z",
    "mergeable":"UNKNOWN","mergeStateStatus":"UNKNOWN","baseRefName":"main","additions":962,"deletions":80,"reviewDecision":"APPROVED",
    "author":{"login":"teammate"},"repository":{"nameWithOwner":"acme/status-tray"},
    "commits":{"nodes":[{"commit":{"statusCheckRollup":null}}]}}]},"b1":{"nodes":[]}}}}
    """#

    private static func node(
        id: String = "PR_1",
        number: Int = 1,
        state: String = "OPEN",
        updatedAt: String = "2026-10-01T00:00:00Z",
        checks: String? = "SUCCESS",
        mergeable: String = "MERGEABLE",
        mergeState: String = "BLOCKED",
        reviewDecision: String? = nil,
        author: String? = "alice",
        runs: String = "[]",
        statuses: String = "[]",
    ) -> String {
        let contexts = #"{"checkRunCountsByState":\#(runs),"statusContextCountsByState":\#(statuses)}"#
        let rollup = checks.map { #"{"state":"\#($0)","contexts":\#(contexts)}"# } ?? "null"
        let decision = reviewDecision.map { #""\#($0)""# } ?? "null"
        let login = author.map { #"{"login":"\#($0)"}"# } ?? "null"
        return #"{"id":"\#(id)","number":\#(number),"title":"t","url":"https://github.com/o/r/pull/\#(number)","state":"\#(state)","isDraft":false,"#
            + #""updatedAt":"\#(updatedAt)","mergeable":"\#(mergeable)","mergeStateStatus":"\#(mergeState)","#
            + #""baseRefName":"main","additions":12,"deletions":3,"reviewDecision":\#(decision),"author":\#(login),"#
            + #""repository":{"nameWithOwner":"o/r"},"commits":{"nodes":[{"commit":{"statusCheckRollup":\#(rollup)}}]}}"#
    }

    private static func decode(_ node: String) throws -> PullRequest {
        try #require(try PullRequestResponse.decode(#"{"data":{"repository":{"b0":{"nodes":[\#(node)]}}}}"#, branches: ["x"])["x"])
    }

    @Test(arguments: [
        "git@github.com:acme/widget.git",
        "ssh://git@github.com/acme/widget.git",
        "ssh://git@github.com:22/acme/widget",
        "https://github.com/acme/widget",
        "https://github.com/acme/widget.git",
        "https://user@github.com/acme/widget.git/",
        "  https://github.com/acme/widget.git\n",
    ])
    func aGitHubRemoteNamesItsRepository(remote: String) {
        #expect(GitHubRepository(remote: remote) == GitHubRepository(owner: "acme", name: "widget"))
    }

    @Test(arguments: [
        "git@gitlab.com:acme/widget.git",
        "https://github.example.com/acme/widget.git",
        "https://notgithub.com/acme/widget",
        "https://github.com/acme",
        "https://github.com/acme/widget/pulls",
        "/srv/git/widget.git",
        "",
    ])
    func anyOtherRemoteHasNoGitHubRepository(remote: String) {
        #expect(GitHubRepository(remote: remote) == nil)
    }

    /// GraphQL has no escaping that a branch name could not break, so no branch text may reach the document.
    @Test func branchesTravelAsVariablesAndNeverAsDocumentText() throws {
        let branches = ["feature/x", "123", "@notes", #"a") { viewer { login } } #"#]
        let arguments = PullRequestQuery.arguments(repository: GitHubRepository(owner: "acme", name: "widget"), branches: branches)
        let document = try #require(arguments.first { $0.hasPrefix("query=") })

        #expect(document.contains("b0: pullRequests(headRefName: $b0"))
        #expect(document.contains("$b3: String!"))
        #expect(!document.contains("feature/x"))
        #expect(!document.contains("viewer"))
        #expect(!arguments.contains("-F"))
        #expect(arguments.starts(with: ["api", "graphql", "-f"]))
        #expect(Array(arguments.suffix(8)) == ["-f", "b0=feature/x", "-f", "b1=123", "-f", "b2=@notes", "-f", #"b3=a") { viewer { login } } #"#])
        #expect(arguments.contains("owner=acme") && arguments.contains("name=widget"))
    }

    @Test func aHeadPrefixTravelsAsASearchVariable() throws {
        let arguments = PullRequestQuery.arguments(repository: GitHubRepository(owner: "acme", name: "widget"), branches: ["x"], headPrefixes: ["ACME-7/"])
        let document = try #require(arguments.first { $0.hasPrefix("query=") })

        #expect(document.contains("s0: search(query: $s0, type: ISSUE, first: 50)"))
        #expect(document.contains("... on PullRequest { headRefName "))
        #expect(!document.contains("ACME-7"))
        #expect(Array(arguments.suffix(4)) == ["-f", "b0=x", "-f", "s0=repo:acme/widget is:pr head:ACME-7/ sort:created-desc"])
    }

    @Test func aSearchFindsTheHeadsThatStartWithItsPrefixAndTheBranchesKeepTheirOwnAnswer() throws {
        func hit(_ head: String, _ node: String) -> String {
            #"{"headRefName":"\#(head)",\#(node.dropFirst())"#
        }
        let hits = [
            hit("ACME-7/fix", Self.node(id: "PR_99", number: 99)),
            hit("ACME-7/revert", Self.node(id: "PR_13", number: 13, state: "MERGED")),
            hit("ACME-70/other", Self.node(id: "PR_20", number: 20)),
            "{}",
        ]
        let response = #"{"data":{"repository":{"b0":{"nodes":[\#(Self.node(id: "PR_12", number: 12))]}},"s0":{"nodes":[\#(hits.joined(separator: ","))]}}}"#

        let found = try PullRequestResponse.decode(response, branches: ["ACME-7/fix"], headPrefixes: ["ACME-7/"])

        #expect(found.mapValues(\.number) == ["ACME-7/fix": 12, "ACME-7/revert": 13])
        #expect(found["ACME-7/revert"]?.status == .merged)
    }

    @Test func threadIDsTravelAsAnArrayVariable() {
        let arguments = PullRequestQuery.threadArguments(ids: ["PR_1", "PR_2"])

        #expect(Array(arguments.suffix(4)) == ["-f", "ids[]=PR_1", "-f", "ids[]=PR_2"])
        #expect(arguments.contains { $0.hasPrefix("query=") && $0.contains("reviewThreads(first: 100)") })
        #expect(arguments.contains { $0.contains("comments(first: 1) { nodes { author { __typename login } } }") })
    }

    @Test func aRecordedResponseMapsEachAliasBackToItsBranch() throws {
        let found = try PullRequestResponse.decode(Self.recorded, branches: ["window-mode", "no-such-branch"])

        let merged = try #require(found["window-mode"])
        #expect(merged.number == 1)
        #expect(merged.state == .merged)
        #expect(merged.status == .merged)
        #expect(merged.checks == nil)
        #expect(merged.url.absoluteString == "https://github.com/acme/status-tray/pull/1")
        #expect(merged.updatedAt == Date(timeIntervalSince1970: 1_791_977_645))
        #expect(found["no-such-branch"] == nil)
    }

    @Test func theOpenPullRequestOfABranchWinsOverANewerMergedOne() throws {
        let nodes = [
            Self.node(id: "PR_9", number: 9, state: "MERGED", updatedAt: "2026-10-30T00:00:00Z"),
            Self.node(id: "PR_7", number: 7, state: "OPEN", updatedAt: "2026-10-01T00:00:00Z", checks: "FAILURE"),
        ]
        let response = #"{"data":{"repository":{"b0":{"nodes":[\#(nodes.joined(separator: ","))]}}}}"#

        let found = try PullRequestResponse.decode(response, branches: ["feature"])

        #expect(found["feature"]?.number == 7)
        #expect(found["feature"]?.status == .checksFailing)
    }

    /// An unknown value must never read as shipped or as ready.
    @Test func valuesGitHubAddsLaterTakeTheirSafeFallback() throws {
        let pullRequest = try Self.decode(Self.node(state: "ARCHIVED", checks: "SKIPPED", mergeable: "MAYBE", mergeState: "QUEUED"))

        #expect(pullRequest.state == .open)
        #expect(pullRequest.mergeable == .unknown)
        #expect(pullRequest.mergeState == .unknown)
        #expect(pullRequest.checks == .pending)
        #expect(pullRequest.status == .checksPending)
    }

    @Test func theQueryAsksForTheDetailsOfTheCard() throws {
        let arguments = PullRequestQuery.arguments(repository: GitHubRepository(owner: "acme", name: "widget"), branches: ["x"])
        let document = try #require(arguments.first { $0.hasPrefix("query=") })

        for field in [
            "baseRefName",
            "additions",
            "deletions",
            "reviewDecision",
            "author { login }",
            "repository { nameWithOwner }",
            "checkRunCountsByState { state count }",
            "statusContextCountsByState { state count }",
        ] {
            #expect(document.contains(field), "missing \(field)")
        }
    }

    @Test func aRecordedResponseCarriesTheDetailsOfThePullRequest() throws {
        let merged = try #require(try PullRequestResponse.decode(Self.recorded, branches: ["window-mode"])["window-mode"])

        #expect(merged.details == PullRequestDetails(
            repository: "acme/status-tray",
            baseBranch: "main",
            author: "teammate",
            reviewDecision: .approved,
            additions: 962,
            deletions: 80,
            checkCounts: nil,
        ))
    }

    /// Anything GitHub adds later counts as pending, so a check never reads as passed before it has.
    @Test func checkCountsLandInTheirBuckets() throws {
        let runs = #"[{"state":"SUCCESS","count":3},{"state":"NEUTRAL","count":1},{"state":"FAILURE","count":1},"#
            + #"{"state":"TIMED_OUT","count":1},{"state":"CANCELLED","count":0},{"state":"SKIPPED","count":2},{"state":"STALE","count":1},"#
            + #"{"state":"IN_PROGRESS","count":1},{"state":"COMPLETED","count":1},{"state":"BRAND_NEW","count":1}]"#
        let statuses = #"[{"state":"SUCCESS","count":2},{"state":"ERROR","count":1},{"state":"EXPECTED","count":1}]"#

        let pullRequest = try Self.decode(Self.node(runs: runs, statuses: statuses))

        #expect(pullRequest.details.checkCounts == CheckCounts(passed: 6, failed: 3, pending: 4, skipped: 3))
    }

    @Test(arguments: [
        ("APPROVED", ReviewDecision?.some(.approved)),
        ("CHANGES_REQUESTED", .changesRequested),
        ("REVIEW_REQUIRED", .reviewRequired),
        ("SOMETHING_NEW", .reviewRequired),
        (nil, nil),
    ])
    func reviewDecisionsNeverReadAsApprovedUnlessGitHubSaysSo(github: String?, expected: ReviewDecision?) throws {
        #expect(try Self.decode(Self.node(reviewDecision: github)).details.reviewDecision == expected)
    }

    @Test func aDeletedAuthorHasNoLogin() throws {
        #expect(try Self.decode(Self.node(author: nil)).details.author == nil)
    }

    @Test(arguments: ["", "not json", #"{"errors":[{"message":"Could not resolve to a Repository"}],"data":{"repository":null}}"#])
    func anUnreadableResponseFails(output: String) {
        #expect(throws: PullRequestError.failed) { try PullRequestResponse.decode(output, branches: ["x"]) }
    }

    @Test func threadsAreCountedByWhoOpenedThem() throws {
        let thread = { (resolved: Bool, login: String?, type: String) in
            let author = login.map { #"{"__typename":"\#(type)","login":"\#($0)"}"# } ?? "null"
            return #"{"isResolved":\#(resolved),"comments":{"nodes":[{"author":\#(author)}]}}"#
        }
        let bot = thread(false, "octo-reviewer", "Bot")
        let threads = [bot, thread(false, "alice", "User"), thread(false, nil, "User"), thread(true, "octo-reviewer", "Bot")]
        let response = #"{"data":{"nodes":[{"id":"PR_1","reviewThreads":{"nodes":[\#(threads.joined(separator: ","))]}},"#
            + #"{"id":"PR_2","reviewThreads":{"nodes":[]}},null]}}"#

        let tallies = try PullRequestResponse.threads(response)

        #expect(tallies["PR_1"] == ReviewThreadTally(unresolved: 3, unresolvedByBots: 1))
        #expect(tallies["PR_2"] == ReviewThreadTally(unresolved: 0, unresolvedByBots: 0))
    }

    @Test(arguments: [
        (#"{"__typename":"Bot","login":"octo-reviewer"}"#, 1),
        (#"{"__typename":"User","login":"octo-reviewer"}"#, 0),
        (#"{"__typename":"User","login":"svc-release-bot"}"#, 1),
        (#"{"__typename":"Mannequin","login":"alice"}"#, 0),
        (#"{"login":"octo-reviewer"}"#, 0),
    ])
    func aThreadIsABotsByItsAccountTypeOrItsLogin(author: String, byBots: Int) throws {
        let thread = #"{"isResolved":false,"comments":{"nodes":[{"author":\#(author)}]}}"#
        let response = #"{"data":{"nodes":[{"id":"PR_1","reviewThreads":{"nodes":[\#(thread)]}}]}}"#

        #expect(try PullRequestResponse.threads(response)["PR_1"] == ReviewThreadTally(unresolved: 1, unresolvedByBots: byBots))
    }

    @Test(arguments: [(Int32(127), PullRequestError.ghMissing), (4, .notAuthenticated), (1, .failed), (2, .failed)])
    func ghExitCodesMapToTheirErrors(status: Int32, expected: PullRequestError) {
        #expect(PullRequestError(status: status) == expected)
    }
}
