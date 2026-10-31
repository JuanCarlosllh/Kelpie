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

    @Test func aProjectOpensThePullRequestOfItsBaseBranch() throws {
        let url = try link(.project(app), found: ["main": pullRequest(1)])

        #expect(url.absoluteString == "https://github.com/acme/app/pull/1")
    }

    @Test(arguments: [Space.scratchpad, .worktree("/w/app/detached"), .worktree("/w/app/feature")])
    func aSpaceWithoutAPullRequestSaysSo(space: Space) {
        #expect(throws: CommandError.invalidArguments("no pull request for this space")) {
            try link(space, found: ["main": pullRequest(1)])
        }
    }
}
