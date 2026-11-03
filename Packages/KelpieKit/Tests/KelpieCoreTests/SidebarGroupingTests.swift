import Foundation
import KelpieCore
import Testing

struct SidebarGroupingTests {
    private let app = ProjectID(rawValue: 1)
    private let notes = ProjectID(rawValue: 2)

    private func fact(
        _ path: String,
        in project: ProjectID? = nil,
        title: String? = nil,
        agents: AgentState? = nil,
        at seconds: Double = 1000,
        pullRequest: PullRequestStatus? = nil,
    ) -> SpaceFacts {
        SpaceFacts(
            space: .worktree(path),
            project: project ?? app,
            title: title ?? path,
            activity: agents.map { SpaceActivity(state: $0, latest: Date(timeIntervalSince1970: seconds)) },
            pullRequest: pullRequest,
        )
    }

    private func groups(_ facts: [SpaceFacts], by grouping: SidebarGrouping, order: ProjectOrder = .manual, pinned: Set<Space> = []) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: order.arrange(facts, by: grouping, pinned: pinned).map { ($0.group.id, $0.spaces.map(\.argument)) })
    }

    private func groupIDs(_ facts: [SpaceFacts], by grouping: SidebarGrouping, order: ProjectOrder = .manual, pinned: Set<Space> = []) -> [String] {
        order.arrange(facts, by: grouping, pinned: pinned).map(\.group.id)
    }

    /// Comments and an unknown tally both read as review, so a row does not hop groups when the tally expires.
    @Test func everyPullRequestStatusLandsInOneBucket() {
        let expected: [PullRequestStatus: PullRequestBucket] = [
            .conflicted: .needsWork, .checksFailing: .needsWork, .behind: .needsWork,
            .checksPending: .inReview, .blocked: .inReview, .botComments: .inReview, .unresolvedComments: .inReview,
            .ready: .ready, .draft: .draft, .merged: .merged, .closed: .closed,
        ]

        #expect(expected.count == PullRequestStatus.allCases.count)
        for status in PullRequestStatus.allCases {
            #expect(PullRequestBucket(status) == expected[status], "\(status)")
        }
    }

    @Test func statusGroupsRunFromWaitingToNoAgentsAndHideEmptyOnes() {
        let facts = [fact("/a", agents: .idle), fact("/b", agents: .waiting), fact("/c"), fact("/d", agents: .running)]

        #expect(groupIDs(facts, by: .status) == ["agents-waiting", "agents-running", "agents-idle", "agents-none"])
        #expect(groups(facts, by: .status)["agents-none"] == ["/c"])
    }

    @Test func pullRequestGroupsFollowTheBucketsThenNoPullRequest() {
        let facts = [
            fact("/merged", pullRequest: .merged), fact("/none"), fact("/comments", pullRequest: .botComments),
            fact("/ready", pullRequest: .ready), fact("/red", pullRequest: .checksFailing),
        ]

        #expect(groupIDs(facts, by: .pullRequest) == [
            "pullRequests-needsWork",
            "pullRequests-inReview",
            "pullRequests-ready",
            "pullRequests-merged",
            "pullRequests-none",
        ])
    }

    @Test func noneIsOneGroupInTheUserOrder() {
        let facts = [fact("/z"), fact("/a", in: notes), fact("/m")]

        #expect(groupIDs(facts, by: .none) == ["all"])
        #expect(groups(facts, by: .none)["all"] == ["/z", "/a", "/m"])
        #expect(ProjectOrder.manual.arrange([], by: .none, pinned: []).isEmpty)
    }

    @Test func theSortOrdersTheSpacesInsideEachGroupAndTiesKeepTheUserOrder() {
        let facts = [fact("/one", title: "app10"), fact("/two", in: notes, title: "app2"), fact("/three", title: "app10")]

        #expect(groups(facts, by: .none, order: .name)["all"] == ["/two", "/one", "/three"])
        #expect(groups(facts, by: .none, order: .added)["all"] == ["/two", "/one", "/three"])
    }

    @Test func agentActivityKeepsOnlySpacesWithAgentsAndPinnedOnesInEveryGrouping() {
        let facts = [fact("/old", agents: .done, at: 1000), fact("/idle"), fact("/new", agents: .done, at: 3000), fact("/picked")]

        let shown = groups(facts, by: .status, order: .activity, pinned: [.worktree("/picked")])

        #expect(shown == ["agents-done": ["/new", "/old"], "agents-none": ["/picked"]])
    }

    @Test func theModeArgumentIsRequiredAndMustBeOneOfTheFour() throws {
        #expect(try SidebarGrouping.target(in: ["mode": "pullRequest"]) == .pullRequest)
        #expect(throws: CommandError.invalidArguments("mode is required")) { try SidebarGrouping.target(in: [:]) }
        #expect(throws: CommandError.invalidArguments("mode must be one of none, status, pullRequest, project")) {
            try SidebarGrouping.target(in: ["mode": "repo"])
        }
        #expect(throws: CommandError.invalidArguments("unknown argument order")) {
            try SidebarGrouping.target(in: ["mode": "none", "order": "name"])
        }
    }
}
