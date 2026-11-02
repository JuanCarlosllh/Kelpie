import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct PullRequestPanelWireTests {
    @Test func aWindowReportsWhatThePullRequestSectionShows() throws {
        let panel = PullRequestPanelSnapshot(space: "scratchpad", absence: "scratchpad", message: "The Scratchpad has no pull request.")
        let window = WindowSnapshot(number: 42, title: "Kelpie", isKey: true, frame: .zero, pullRequestPanel: panel)

        let line = try LineCodec.encode(AppSnapshot(version: "1", windows: [window]))

        #expect(String(bytes: line, encoding: .utf8)?.contains(
            #""pullRequestPanel":{"absence":"scratchpad","isLoading":false,"message":"The Scratchpad has no pull request.","space":"scratchpad"}"#,
        ) == true)
    }

    /// Smoke and scripts open a check by the ID they read here.
    @Test func aLoadedPanelReportsCheckIDs() throws {
        let check = PullRequestCheck(id: "CR_1", name: "build", outcome: .failing, isRequired: true, detailsURL: nil, pageURL: nil)
        let activity = PullRequestActivity(id: "PR_7", checks: [check], moreChecks: 0, reviews: [], requested: [], threads: [], hasMoreThreads: false)
        let panel = PullRequestPanelSnapshot(space: "/w/app/x", id: "PR_7", number: 7, activity: activity)
        let window = WindowSnapshot(number: 1, title: "", isKey: true, frame: .zero, pullRequestPanel: panel)

        let line = try LineCodec.encode(AppSnapshot(version: "1", windows: [window]))

        let checks = #""checks":[{"id":"CR_1","isRequired":true,"name":"build","outcome":"failing"}]"#
        #expect(String(bytes: line, encoding: .utf8)?.contains(checks) == true)
    }

    /// Scripts and agents read the conversation here, and open a comment by its ID.
    @Test func aLoadedPanelReportsItsComments() throws {
        let comment = PullRequestComment(
            id: "PRR_1",
            author: "svc-release-bot",
            isBot: true,
            avatarURL: nil,
            body: "LGTM",
            kind: .approval,
            createdAt: Date(timeIntervalSince1970: 0),
            url: nil,
        )
        let activity = PullRequestActivity(
            id: "PR_7",
            checks: [],
            moreChecks: 0,
            reviews: [],
            requested: [],
            threads: [],
            hasMoreThreads: false,
            comments: [comment],
            hasMoreComments: true,
            emoji: ["wave": "👋"],
        )
        let panel = PullRequestPanelSnapshot(space: "/w/app/x", id: "PR_7", number: 7, activity: activity)
        let window = WindowSnapshot(number: 1, title: "", isKey: true, frame: .zero, pullRequestPanel: panel)

        let text = try #require(String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [window])), encoding: .utf8))

        #expect(text.contains(#""author":"svc-release-bot","body":"LGTM""#))
        #expect(text.contains(#""id":"PRR_1","isBot":true,"kind":"approval""#))
        #expect(text.contains(#""hasMoreComments":true"#))
        #expect(text.contains(#""emoji":{"wave":"👋"}"#))
    }
}
