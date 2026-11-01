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
}
