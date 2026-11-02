import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

enum StatusHistoryFixture {
    static let base = Date(timeIntervalSince1970: 1_793_364_000)

    /// Shape recorded from `gh api repos/{owner}/{repo}/commits/{sha}/statuses` on 2026-11-02, scrubbed of its links.
    static func post(_ id: Int, _ context: String, _ state: String, at seconds: TimeInterval) -> String {
        let time = (base + seconds).formatted(.iso8601)
        return #"{"url":"https://api.github.com/repos/acme/app/statuses/0a1b2c3d","id":\#(id),"node_id":"SC_\#(id)","state":"\#(state)","#
            + #""description":"CircleCI is running your tests","target_url":"https://circleci.com/gh/acme/app/\#(id)","#
            + #""context":"\#(context)","created_at":"\#(time)","updated_at":"\#(time)"}"#
    }

    static func history(_ posts: [String]) -> String {
        "[\(posts.joined(separator: ","))]"
    }

    /// The build ran twice. GitHub lists the newest post first.
    static let posts = [
        post(6, "ci/circleci: build", "failure", at: 1159),
        post(5, "ci/circleci: lint", "pending", at: 846),
        post(4, "ci/circleci: build", "pending", at: 850),
        post(3, "ci/circleci: notify", "success", at: 700),
        post(2, "ci/circleci: build", "success", at: 400),
        post(1, "ci/circleci: build", "pending", at: 280),
    ]
}

struct GitHubStatusHistoryWireTests {
    private let base = StatusHistoryFixture.base

    private func runs(_ posts: [String] = StatusHistoryFixture.posts) throws -> [String: StatusRun] {
        try CommitStatusHistory.runs(StatusHistoryFixture.history(posts))
    }

    /// A rerun posts pending again, so a status runs from the pending post right before its last final one.
    @Test func aStatusRunsFromItsLastPendingPostToItsFinalOne() throws {
        #expect(try runs()["ci/circleci: build"] == StatusRun(start: base + 850, end: base + 1159))
    }

    @Test func aStatusStillPendingHasNoRun() throws {
        #expect(try runs()["ci/circleci: lint"] == nil)
    }

    @Test func aFinalPostWithoutAPendingOneHasNoStart() throws {
        #expect(try runs()["ci/circleci: notify"] == StatusRun(start: nil, end: base + 700))
    }

    /// A CI that posts once when it queues a job and again when it starts it ran from the first post.
    @Test func aQueuedStatusStartsAtItsFirstPendingPost() throws {
        let posts = [
            StatusHistoryFixture.post(3, "deploy", "success", at: 300),
            StatusHistoryFixture.post(2, "deploy", "pending", at: 120),
            StatusHistoryFixture.post(1, "deploy", "pending", at: 100),
        ]

        #expect(try runs(posts)["deploy"] == StatusRun(start: base + 100, end: base + 300))
    }

    /// Posts in the same second keep their order by ID, which GitHub hands out in sequence.
    @Test func theOrderOfThePostsDoesNotMatter() throws {
        let posts = [StatusHistoryFixture.post(8, "fast", "success", at: 10), StatusHistoryFixture.post(7, "fast", "pending", at: 10)]

        #expect(try runs(StatusHistoryFixture.posts.reversed()) == runs())
        #expect(try runs(posts.reversed()) == ["fast": StatusRun(start: base + 10, end: base + 10)])
    }

    @Test(arguments: ["", "{}", "not json"])
    func aHistoryThatIsNotAListFails(output: String) {
        #expect(throws: PullRequestError.failed) { try CommitStatusHistory.runs(output) }
    }

    /// `gh api` sends `-f` fields as a body unless told to GET, and `-F` would read `@file`.
    @Test func theHistoryIsAskedWithAGetAndPlainFields() {
        let arguments = CommitStatusHistory.arguments(repository: "acme/app", commit: "0a1b2c3d")

        #expect(arguments == ["api", "-X", "GET", "repos/acme/app/commits/0a1b2c3d/statuses", "-f", "per_page=100"])
    }
}

struct ActivityReplyTests {
    private let reply: ActivityReply
    private let failedAt: Date

    init() throws {
        reply = try PullRequestActivityResponse.decode(ActivityFixture.recorded)
        failedAt = try Date("2026-10-30T12:59:19Z", strategy: .iso8601)
    }

    @Test func aReplyNamesWhereItsStatusesLive() {
        #expect(reply.repository == "acme/app")
        #expect(reply.commit == "0a1b2c3d")
    }

    /// GraphQL keeps only the end of a finished status, so its start comes from the history.
    @Test func aFinishedStatusTakesItsStartFromItsRun() {
        let start = failedAt.addingTimeInterval(-309)

        let checks = reply.activity(timedBy: ["ci/circleci: build": StatusRun(start: start, end: failedAt)]).checks

        #expect(checks[2].startedAt == start)
        #expect(checks[2].completedAt == failedAt)
        #expect(Array(checks[...1]) == Array(reply.activity.checks[...1]))
        #expect(Array(checks[3...]) == Array(reply.activity.checks[3...]))
    }

    /// The history and the reply can disagree when a rerun lands between the two asks.
    @Test func aRunThatEndedAtAnotherTimeIsNotThisStatus() {
        let checks = reply.activity(timedBy: ["ci/circleci: build": StatusRun(start: failedAt, end: failedAt.addingTimeInterval(60))]).checks

        #expect(checks[2].startedAt == nil)
    }

    /// Only finished statuses need the history: a running one already starts at its pending post.
    @Test func aReplyIsTimedOnceEachFinishedStatusHasItsRun() {
        #expect(!reply.isTimed(by: [:]))
        #expect(reply.isTimed(by: ["ci/circleci: build": StatusRun(start: nil, end: failedAt)]))
        #expect(!reply.isTimed(by: ["ci/circleci: build": StatusRun(start: nil, end: failedAt.addingTimeInterval(1))]))
    }
}
