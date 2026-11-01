import Foundation
import KelpieCore

func pullRequest(
    _ number: Int,
    mergeState: MergeStateStatus = .clean,
    checks: CheckState? = .success,
    details: PullRequestDetails = details(),
    threads: ReviewThreadTally? = nil,
) -> PullRequest {
    PullRequest(
        id: "PR_\(number)",
        number: number,
        title: "Change \(number)",
        url: URL(string: "https://github.com/acme/app/pull/\(number)")!,
        state: .open,
        isDraft: false,
        updatedAt: Date(timeIntervalSince1970: 0),
        mergeable: .mergeable,
        mergeState: mergeState,
        checks: checks,
        details: details,
        threads: threads,
    )
}

func details(review: ReviewDecision? = nil, checks: CheckCounts? = nil, additions: Int = 1, deletions: Int = 0) -> PullRequestDetails {
    PullRequestDetails(
        repository: "acme/app",
        baseBranch: "main",
        author: "ana",
        reviewDecision: review,
        additions: additions,
        deletions: deletions,
        checkCounts: checks,
    )
}
