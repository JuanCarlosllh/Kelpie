import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct PullRequestLinkTests {
    private let app = ProjectID(rawValue: 1)
    private let feature = "/w/app/feature"

    private var workspace: Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([
            Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false),
            Worktree(path: "/w/app/detached", head: "abc1234", branch: nil, isPrunable: false),
        ], of: app)
        return workspace
    }

    private func link(_ space: Space, found: [String: PullRequest]) throws(CommandError) -> URL {
        try PullRequestLink.url(of: space, in: workspace) { $0 == app ? found : [:] }
    }

    @Test func aWorktreeOpensThePullRequestOfItsBranch() throws {
        let url = try link(.worktree(feature), found: ["ACME-1/feature": pullRequest(7), "main": pullRequest(1)])

        #expect(url.absoluteString == "https://github.com/acme/app/pull/7")
    }

    @Test func aNumberOpensAnotherPullRequestOfTheTask() throws {
        let found = ["ACME-1/feature": pullRequest(7), "ACME-1/revert": pullRequest(8), "ACME-2/other": pullRequest(9)]
        let url = try PullRequestLink.url(of: .worktree(feature), number: 8, in: workspace) { $0 == app ? found : [:] }

        #expect(url.absoluteString == "https://github.com/acme/app/pull/8")
        #expect(throws: CommandError.invalidArguments("no pull request #9 for this space")) {
            try PullRequestLink.url(of: .worktree(feature), number: 9, in: workspace) { $0 == app ? found : [:] }
        }
    }

    @Test func aProjectOpensThePullRequestOfItsBaseBranch() throws {
        let url = try link(.project(app), found: ["main": pullRequest(1)])

        #expect(url.absoluteString == "https://github.com/acme/app/pull/1")
    }

    private var activities: PullRequestActivityRefresh {
        let checks = [
            PullRequestCheck(
                id: "CR_1",
                name: "build",
                outcome: .failing,
                isRequired: false,
                detailsURL: URL(string: "https://app.circleci.com/pipelines/1"),
                pageURL: URL(string: "https://github.com/acme/app/runs/1"),
            ),
            PullRequestCheck(id: "SC_1", name: "lint", outcome: .failing, isRequired: false, detailsURL: URL(string: "http://ci.example/1"), pageURL: nil),
        ]
        let threads = [
            PullRequestThread(
                id: "T_1",
                path: "a.swift",
                line: 1,
                isFileLevel: false,
                author: "ana",
                excerpt: "x",
                isOutdated: false,
                isByBot: false,
                url: URL(string: "https://github.com/acme/app/pull/7#discussion_r1"),
            ),
            PullRequestThread(
                id: "T_2",
                path: "a.swift",
                line: 2,
                isFileLevel: false,
                author: "ana",
                excerpt: "x",
                isOutdated: false,
                isByBot: false,
                url: URL(string: "https://example.com/phish"),
            ),
        ]
        let comments = [
            comment(
                "IC_1",
                body: "[docs](https://docs.example/a) [js](javascript:alert(1)) [rel](/acme/app/pull/1)",
                url: "https://github.com/acme/app/pull/7#issuecomment-1",
            ),
            comment("IC_2", body: "Moved", url: "https://example.com/phish"),
        ]
        var refresh = PullRequestActivityRefresh()
        refresh.apply(
            PullRequestActivity(
                id: "PR_7",
                checks: checks,
                moreChecks: 0,
                reviews: [],
                requested: [],
                threads: threads,
                hasMoreThreads: false,
                comments: comments,
            ),
            at: .now,
        )
        return refresh
    }

    private func comment(_ id: String, body: String, url: String) -> PullRequestComment {
        PullRequestComment(
            id: id,
            author: "ana",
            isBot: false,
            avatarURL: nil,
            body: body,
            kind: .comment,
            createdAt: .now,
            url: URL(string: url),
        )
    }

    private func link(_ item: PullRequestItem) throws(CommandError) -> URL {
        try PullRequestLink
            .url(of: .worktree(feature), item: item, in: workspace, activities: activities) { $0 == app ? ["ACME-1/feature": pullRequest(7)] : [:] }
    }

    @Test func aCheckOpensItsLink() throws {
        #expect(try link(.check("CR_1")).absoluteString == "https://app.circleci.com/pipelines/1")
        #expect(try link(.check("SC_1")).absoluteString == "https://github.com/acme/app/pull/7/checks")
    }

    @Test func aThreadOpensItsGitHubComment() throws {
        #expect(try link(.thread("T_1")).absoluteString == "https://github.com/acme/app/pull/7#discussion_r1")
    }

    /// Command errors reach the log, so they never repeat the ID that was passed.
    @Test func anIDNotInTheShownActivityFails() {
        #expect(throws: CommandError.invalidArguments("no such check on this pull request")) { try link(.check("CR_9")) }
        #expect(throws: CommandError.invalidArguments("no such thread on this pull request")) { try link(.thread("T_9")) }
    }

    @Test func aThreadLinkOffGitHubNeverOpens() {
        #expect(throws: CommandError.invalidArguments("this thread has no GitHub link")) { try link(.thread("T_2")) }
    }

    @Test func aCommentOpensOnGitHub() throws {
        #expect(try link(.comment("IC_1", link: nil)).absoluteString == "https://github.com/acme/app/pull/7#issuecomment-1")
    }

    /// The view asks by the link it drew, and only a web link that the comment holds opens.
    @Test(arguments: ["https://docs.example/a", "https://github.com/acme/app/pull/1"])
    func aLinkInTheCommentOpens(url: String) throws {
        #expect(try link(.comment("IC_1", link: url)).absoluteString == url)
    }

    @Test(arguments: ["https://elsewhere.example", "javascript:alert(1)", "/acme/app/pull/1"])
    func aLinkTheCommentDoesNotHoldNeverOpens(url: String) {
        #expect(throws: CommandError.invalidArguments("this comment has no such link")) { try link(.comment("IC_1", link: url)) }
    }

    @Test func anUnknownOrOffGitHubCommentFails() {
        #expect(throws: CommandError.invalidArguments("no such comment on this pull request")) { try link(.comment("IC_9", link: nil)) }
        #expect(throws: CommandError.invalidArguments("this comment has no GitHub link")) { try link(.comment("IC_2", link: nil)) }
    }

    @Test(arguments: [Space.scratchpad, .worktree("/w/app/detached"), .worktree("/w/app/feature")])
    func aSpaceWithoutAPullRequestSaysSo(space: Space) {
        #expect(throws: CommandError.invalidArguments("no pull request for this space")) {
            try link(space, found: ["main": pullRequest(1)])
        }
    }
}
