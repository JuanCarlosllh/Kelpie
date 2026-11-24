import Foundation
import KelpieCore
import Testing

private func pullRequest(_ number: Int, state: PullRequestState = .open, checks: CheckState = .success) -> PullRequest {
    PullRequest(
        id: "PR_\(number)",
        number: number,
        title: "t",
        url: URL(string: "https://github.com/o/r/pull/\(number)")!,
        state: state,
        isDraft: false,
        updatedAt: Date(timeIntervalSince1970: 0),
        mergeable: .mergeable,
        mergeState: .clean,
        checks: checks,
        details: PullRequestDetails(repository: "o/r", baseBranch: "main", author: "ana", reviewDecision: nil, additions: 1, deletions: 0, checkCounts: nil),
    )
}

struct IssuePullRequestsTests {
    @Test(arguments: [
        ("ACME-54321/3-21-upgrade", "ACME-54321/"),
        ("ACME-7-fix-login", "ACME-7-"),
        ("ACME-7_fix", "ACME-7_"),
        ("ACME-7", "ACME-7/"),
    ])
    func aBranchThatStartsWithAnIssueKeyHasItsPrefix(branch: String, prefix: String) {
        #expect(IssuePullRequests.prefix(of: branch) == prefix)
    }

    @Test(arguments: ["feature/ACME-7-fix", "test/readme", "main", "ACME-7a", #"ACME-7"x"#, "ACME-7 x"])
    func aBranchWithoutAnIssueKeyInFrontHasNoPrefix(branch: String) {
        #expect(IssuePullRequests.prefix(of: branch) == nil)
    }

    @Test func aTaskHoldsItsBranchAndTheBranchesThatShareItsIssueKey() {
        let known = [
            "ACME-7/fix": pullRequest(12),
            "ACME-7/revert": pullRequest(13),
            "ACME-7/first": pullRequest(9, state: .merged),
            "ACME-70/other": pullRequest(20),
            "ACME-8/other": pullRequest(21),
            "main": pullRequest(1),
        ]

        #expect(IssuePullRequests.of(branch: "ACME-7/fix", in: known).map(\.number) == [9, 12, 13])
    }

    @Test func aBranchWithoutAnIssueKeyHoldsOnlyItsOwnPullRequest() {
        let known = ["test/readme": pullRequest(4), "test/other": pullRequest(5)]

        #expect(IssuePullRequests.of(branch: "test/readme", in: known).map(\.number) == [4])
        #expect(IssuePullRequests.of(branch: "test/none", in: known).isEmpty)
    }

    @Test func theTallyCountsEachStatusInTheOrderOfTheStatuses() {
        let pullRequests = [pullRequest(1), pullRequest(2, checks: .failure), pullRequest(3), pullRequest(4, state: .merged)]

        #expect(IssuePullRequests.tally(pullRequests) == [
            StatusCount(status: .merged, count: 1),
            StatusCount(status: .checksFailing, count: 1),
            StatusCount(status: .ready, count: 2),
        ])
    }
}
