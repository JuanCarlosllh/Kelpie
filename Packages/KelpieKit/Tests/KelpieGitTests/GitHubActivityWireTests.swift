import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

enum ActivityFixture {
    /// Shape recorded from `gh api graphql` on a private pull request on 2026-11-01, scrubbed of its text,
    /// with states edited so one reply covers every branch of the decoder.
    static let recorded = #"""
    {"data":{"node":{"id":"PR_50","repository":{"nameWithOwner":"acme/app"},
    "commits":{"nodes":[{"commit":{"oid":"0a1b2c3d","statusCheckRollup":{"contexts":{"totalCount":9,"nodes":[
    {"__typename":"CheckRun","id":"CR_1","name":"test / unit","status":"IN_PROGRESS","conclusion":null,"isRequired":false,
    "detailsUrl":"https://github.com/acme/app/actions/runs/1/job/1","url":"https://github.com/acme/app/runs/1",
    "startedAt":"2026-10-30T12:53:13Z","completedAt":null,"title":null,
    "checkSuite":{"app":{"name":"GitHub Actions"},"workflowRun":{"workflow":{"name":"CI"}}}},
    {"__typename":"CheckRun","id":"CR_2","name":"Codacy Static Code Analysis","status":"COMPLETED","conclusion":"SUCCESS","isRequired":false,
    "detailsUrl":"https://app.codacy.com/gh/acme/app/pull-requests/50","url":"https://github.com/acme/app/runs/2",
    "startedAt":"2026-10-30T12:53:52Z","completedAt":"2026-10-30T12:53:52Z","title":"Up to standards",
    "checkSuite":{"app":{"name":"Codacy Production"},"workflowRun":null}},
    {"__typename":"StatusContext","id":"SC_1","context":"ci/circleci: build","state":"FAILURE","isRequired":false,
    "targetUrl":"https://circleci.com/gh/acme/app/101","description":"Your tests failed on CircleCI","createdAt":"2026-10-30T12:59:19Z"},
    {"__typename":"StatusContext","id":"SC_2","context":"ci/circleci: lint","state":"PENDING","isRequired":false,
    "targetUrl":"https://circleci.com/gh/acme/app/102","description":null,"createdAt":"2026-10-30T12:54:06Z"},
    {"__typename":"CheckRun","id":"CR_3","name":"ci/circleci: deploy","status":"COMPLETED","conclusion":"SUCCESS","isRequired":true,
    "detailsUrl":"https://app.circleci.com/pipelines/github/acme/app/7/workflows/w1","url":"https://github.com/acme/app/runs/3",
    "startedAt":"2026-10-30T12:53:13Z","completedAt":"2026-10-30T13:02:49Z","title":"","checkSuite":{"app":null,"workflowRun":null}}]}}}}]},
    "latestOpinionatedReviews":{"nodes":[{"author":{"login":"ben"},"state":"APPROVED"},{"author":{"login":"cleo"},"state":"COMMENTED"},
    {"author":{"login":"dara"},"state":"CHANGES_REQUESTED"},{"author":null,"state":"APPROVED"}]},
    "reviewRequests":{"nodes":[{"requestedReviewer":{"__typename":"Team","slug":"platform"}},
    {"requestedReviewer":{"__typename":"User","login":"dara"}},{"requestedReviewer":null}]},
    "reviewThreads":{"totalCount":5,"nodes":[
    {"id":"PRRT_1","isResolved":false,"isOutdated":false,"path":"Sources/App/Catalog.swift","line":41,"originalLine":41,"subjectType":"LINE",
    "comments":{"nodes":[{"author":{"__typename":"Bot","login":"octo-reviewer"},"bodyText":"Consider extracting this into a helper.",
    "url":"https://github.com/acme/app/pull/50#discussion_r1"}]}},
    {"id":"PRRT_2","isResolved":false,"isOutdated":true,"path":"Sources/App/Loader.swift","line":null,"originalLine":82,"subjectType":"LINE",
    "comments":{"nodes":[{"author":{"__typename":"Bot","login":"octo-reviewer"},"bodyText":"\n\nThis retry never stops.\nIt also hides the error.",
    "url":"https://github.com/acme/app/pull/50#discussion_r2"}]}},
    {"id":"PRRT_3","isResolved":false,"isOutdated":false,"path":"README.md","line":null,"originalLine":null,"subjectType":"FILE",
    "comments":{"nodes":[{"author":{"__typename":"Bot","login":"octo-reviewer"},"bodyText":"Document the new flag.",
    "url":"https://github.com/acme/app/pull/50#discussion_r3"}]}},
    {"id":"PRRT_4","isResolved":false,"isOutdated":false,"path":"Sources/App/Catalog.swift","line":44,"originalLine":44,"subjectType":"LINE",
    "comments":{"nodes":[{"author":{"__typename":"User","login":"ana"},"bodyText":"Why not reuse the cache?",
    "url":"https://github.com/acme/app/pull/50#discussion_r4"}]}},
    {"id":"PRRT_5","isResolved":true,"isOutdated":false,"path":"Sources/App/Old.swift","line":44,"originalLine":44,"subjectType":"LINE",
    "comments":{"nodes":[{"author":{"__typename":"Bot","login":"octo-reviewer"},"bodyText":"Fixed.",
    "url":"https://github.com/acme/app/pull/50#discussion_r5"}]}}]},
    "comments":{"totalCount":4,"nodes":[
    {"id":"IC_1","author":{"__typename":"Bot","login":"octo-reviewer","avatarUrl":"https://avatars.githubusercontent.com/in/1?s=48&v=4"},
    "body":"## Walkthrough\n\nThis change adds a `cache`.","createdAt":"2026-10-30T12:18:07Z",
    "url":"https://github.com/acme/app/pull/50#issuecomment-1","isMinimized":false},
    {"id":"IC_2","author":{"__typename":"User","login":"svc-release-bot","avatarUrl":"https://avatars.githubusercontent.com/u/2?s=48&v=4"},
    "body":"Preview ready :rocket:","createdAt":"2026-10-30T12:25:41Z","url":"https://github.com/acme/app/pull/50#issuecomment-2","isMinimized":false},
    {"id":"IC_3","author":null,"body":"Old note","createdAt":"2026-10-30T11:00:00Z",
    "url":"https://github.com/acme/app/pull/50#issuecomment-3","isMinimized":false},
    {"id":"IC_4","author":{"__typename":"Bot","login":"octo-reviewer","avatarUrl":"https://avatars.githubusercontent.com/in/1?s=48&v=4"},
    "body":"## Walkthrough\n\nAn older run.","createdAt":"2026-10-29T09:00:00Z",
    "url":"https://github.com/acme/app/pull/50#issuecomment-4","isMinimized":true}]},
    "reviews":{"nodes":[
    {"id":"PRR_1","author":{"__typename":"User","login":"ben","avatarUrl":"https://avatars.githubusercontent.com/u/3?s=48&v=4"},
    "body":"LGTM, one nit.","state":"APPROVED","submittedAt":"2026-10-30T13:00:00Z",
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-1","isMinimized":false},
    {"id":"PRR_2","author":{"__typename":"User","login":"dara","avatarUrl":"https://avatars.githubusercontent.com/u/4?s=48&v=4"},
    "body":"Please split this.","state":"CHANGES_REQUESTED","submittedAt":"2026-10-30T13:05:00Z",
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-2","isMinimized":false},
    {"id":"PRR_3","author":{"__typename":"User","login":"cleo","avatarUrl":"https://avatars.githubusercontent.com/u/5?s=48&v=4"},
    "body":"  \n","state":"COMMENTED","submittedAt":"2026-10-30T13:06:00Z",
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-3","isMinimized":false},
    {"id":"PRR_4","author":{"__typename":"User","login":"ana","avatarUrl":"https://avatars.githubusercontent.com/u/6?s=48&v=4"},
    "body":"Thoughts inline.","state":"COMMENTED","submittedAt":"2026-10-30T13:10:00Z",
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-4","isMinimized":false},
    {"id":"PRR_5","author":{"__typename":"User","login":"ana","avatarUrl":"https://avatars.githubusercontent.com/u/6?s=48&v=4"},
    "body":"Draft","state":"PENDING","submittedAt":null,
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-5","isMinimized":false},
    {"id":"PRR_6","author":{"__typename":"User","login":"ben","avatarUrl":"https://avatars.githubusercontent.com/u/3?s=48&v=4"},
    "body":"Was wrong.","state":"DISMISSED","submittedAt":"2026-10-30T12:40:00Z",
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-6","isMinimized":false},
    {"id":"PRR_7","author":{"__typename":"Bot","login":"octo-reviewer","avatarUrl":"https://avatars.githubusercontent.com/in/1?s=48&v=4"},
    "body":"Superseded.","state":"COMMENTED","submittedAt":"2026-10-30T12:20:00Z",
    "url":"https://github.com/acme/app/pull/50#pullrequestreview-7","isMinimized":true}]}}}}
    """#

    /// What gh prints when GitHub answers with data beside an error.
    static var partial: String {
        recorded.replacingOccurrences(of: #"{"data":"#, with: #"{"errors":[{"message":"team not visible"}],"data":"#)
    }
}

struct GitHubActivityWireTests {
    private func decode(_ output: String = ActivityFixture.recorded) throws -> PullRequestActivity {
        try PullRequestActivityResponse.decode(output).activity
    }

    @Test func checkRunsAndCommitStatusesBecomeOneList() throws {
        let checks = try decode().checks

        #expect(checks.map(\.id) == ["CR_1", "CR_2", "SC_1", "SC_2", "CR_3"])
        #expect(checks.map(\.outcome) == [.running, .passed, .failing, .running, .passed])
        #expect(checks.map(\.name)[2] == "ci/circleci: build")
        #expect(checks.filter(\.isRequired).map(\.id) == ["CR_3"])
    }

    /// CircleCI's legacy statuses link only to CircleCI, and check runs carry both pages.
    @Test func eachCheckKeepsItsCIAndGitHubPages() throws {
        let checks = try decode().checks

        #expect(checks[2].detailsURL?.absoluteString == "https://circleci.com/gh/acme/app/101")
        #expect(checks[2].pageURL == nil)
        #expect(checks[4].pageURL?.absoluteString == "https://github.com/acme/app/runs/3")
    }

    /// An Actions job reads by its workflow, and another check by the app that ran it.
    @Test func eachCheckSaysWhereItRanAndWhatItFound() throws {
        let checks = try decode().checks

        #expect(checks.map(\.source) == ["CI", "Codacy Production", nil, nil, nil])
        #expect(checks.map(\.summary) == [nil, "Up to standards", "Your tests failed on CircleCI", nil, nil])
    }

    /// A status keeps one time: when it started while it runs, and when it ended once done.
    @Test func checksKeepWhenTheyStartedAndEnded() throws {
        let checks = try decode().checks
        let first = try Date("2026-10-30T12:53:13Z", strategy: .iso8601)

        #expect(checks[0].startedAt == first)
        #expect(checks[0].completedAt == nil)
        #expect(checks[2].startedAt == nil)
        #expect(checks[2].completedAt == first.addingTimeInterval(366))
        #expect(checks[3].startedAt == first.addingTimeInterval(53))
        #expect(checks[3].completedAt == nil)
        #expect(checks[4].completedAt == first.addingTimeInterval(576))
    }

    /// The header counts are exact, so the list says how many it left out.
    @Test func checksBeyondTheFetchedOnesAreCounted() throws {
        #expect(try decode().moreChecks == 4)
    }

    /// A reviewer asked again after requesting changes is waited on, not blocking with an old verdict.
    @Test func reviewsKeepVerdictsOfReviewersNotAskedAgain() throws {
        let activity = try decode()

        #expect(activity.reviews == [PullRequestReview(login: "ben", verdict: .approved)])
        #expect(activity.requested == ["platform", "dara"])
    }

    @Test func onlyUnresolvedThreadsShow() throws {
        let threads = try decode().threads

        #expect(threads.map(\.id) == ["PRRT_1", "PRRT_2", "PRRT_3", "PRRT_4"])
        #expect(threads.map(\.isByBot) == [true, true, true, false])
        #expect(threads[3].author == "ana")
        #expect(threads[0].link?.absoluteString == "https://github.com/acme/app/pull/50#discussion_r1")
    }

    /// GitHub drops `line` once the code moved, but the original line still says where the comment was.
    @Test func anOutdatedThreadKeepsItsOriginalLine() throws {
        let outdated = try decode().threads[1]

        #expect(outdated.isOutdated)
        #expect(outdated.line == 82)
        #expect(outdated.excerpt == "This retry never stops.")
    }

    @Test func aFileThreadHasNoLine() throws {
        let file = try decode().threads[2]

        #expect(file.isFileLevel)
        #expect(file.line == nil)
    }

    @Test func moreThreadsThanFetchedSaySo() throws {
        let activity = try decode(ActivityFixture.recorded.replacingOccurrences(of: #""totalCount":5"#, with: #""totalCount":120"#))

        #expect(activity.hasMoreThreads)
        #expect(try !decode().hasMoreThreads)
    }

    /// Hidden posts, empty review bodies and the viewer's unsent review are not part of the conversation.
    @Test func conversationCommentsAndReviewTextsBecomeOneList() throws {
        let comments = try decode().comments

        #expect(comments.map(\.id) == ["IC_1", "IC_2", "IC_3", "PRR_1", "PRR_2", "PRR_4", "PRR_6"])
    }

    /// svc-release-bot is a plain user on GitHub, and still reads as a bot.
    @Test func eachCommentKnowsWhetherABotWroteIt() throws {
        let comments = try decode().comments

        #expect(comments.filter(\.isBot).map(\.id) == ["IC_1", "IC_2"])
        #expect(comments[0].author == "octo-reviewer")
        #expect(comments[0].avatarURL?.absoluteString == "https://avatars.githubusercontent.com/in/1?s=48&v=4")
    }

    @Test func aGoneAuthorReadsAsGhost() throws {
        let gone = try decode().comments[2]

        #expect(gone.author == "ghost")
        #expect(!gone.isBot)
        #expect(gone.avatarURL == nil)
    }

    @Test func aReviewCarriesItsVerdict() throws {
        let comments = try decode().comments

        #expect(comments.map(\.kind) == [.comment, .comment, .comment, .approval, .changeRequest, .review, .review])
    }

    /// The renderer reads the markdown, so the body arrives exactly as written.
    @Test func aBodyKeepsItsMarkdown() throws {
        let comment = try decode().comments[0]

        #expect(comment.body == "## Walkthrough\n\nThis change adds a `cache`.")
        #expect(comment.url?.absoluteString == "https://github.com/acme/app/pull/50#issuecomment-1")
    }

    @Test func aReviewIsDatedWhenItWasSubmitted() throws {
        let review = try decode().comments[3]

        #expect(try review.createdAt == Date("2026-10-30T13:00:00Z", strategy: .iso8601))
    }

    @Test func moreCommentsThanFetchedSaySo() throws {
        let activity = try decode(ActivityFixture.recorded.replacingOccurrences(of: #""totalCount":4,"#, with: #""totalCount":80,"#))

        #expect(activity.hasMoreComments)
        #expect(try !decode().hasMoreComments)
    }

    @Test func theQueryAsksForCommentsAndReviewTexts() {
        let document = PullRequestActivityQuery.document

        #expect(document.contains("comments(last: 50) { totalCount nodes { id author { __typename login avatarUrl(size: 48) }"))
        #expect(document.contains("reviews(last: 50) { nodes { id author { __typename login avatarUrl(size: 48) } body state submittedAt"))
    }

    @Test func theQueryAsksForTheAccountTypeOfWhoOpenedAThread() {
        #expect(PullRequestActivityQuery.document.contains("comments(first: 1) { nodes { author { __typename login } bodyText url } }"))
    }

    @Test func aReplyWithDataAndErrorsUsesTheData() throws {
        #expect(try decode(ActivityFixture.partial).id == "PR_50")
    }

    @Test(arguments: [
        #"{"data":null,"errors":[{"message":"Could not resolve to a node"}]}"#,
        #"{"data":{"node":null}}"#,
        "",
    ])
    func aReplyWithoutThePullRequestFails(output: String) {
        #expect(throws: PullRequestError.failed) { try decode(output) }
    }

    /// `-F` reads `@file` and retypes values, so the ID must ride as a plain string.
    @Test func theIDIsAStringVariable() {
        let arguments = PullRequestActivityQuery.arguments(id: "PR_kwDO")

        #expect(arguments.suffix(2) == ["-f", "id=PR_kwDO"])
        #expect(!arguments.contains("-F"))
    }
}
