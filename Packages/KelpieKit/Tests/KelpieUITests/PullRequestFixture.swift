import Foundation
import KelpieCore

func pullRequest(_ number: Int, mergeState: MergeStateStatus = .clean, checks: CheckState? = .success) -> PullRequest {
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
    )
}
