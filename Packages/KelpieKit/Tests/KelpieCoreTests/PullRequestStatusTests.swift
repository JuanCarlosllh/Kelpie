import Foundation
import KelpieCore
import Testing

/// Ready to merge, so each test varies exactly one field.
private func pullRequest(
    number: Int = 1,
    state: PullRequestState = .open,
    isDraft: Bool = false,
    updatedAt: TimeInterval = 0,
    mergeable: Mergeable = .mergeable,
    mergeState: MergeStateStatus = .clean,
    checks: CheckState? = .success,
    threads: ReviewThreadTally? = nil,
    url: String? = nil,
) -> PullRequest {
    PullRequest(
        id: "PR_\(number)",
        number: number,
        title: "test",
        url: URL(string: url ?? "https://github.com/o/r/pull/\(number)")!,
        state: state,
        isDraft: isDraft,
        updatedAt: Date(timeIntervalSince1970: updatedAt),
        mergeable: mergeable,
        mergeState: mergeState,
        checks: checks,
        details: PullRequestDetails(repository: "o/r", baseBranch: "main", author: "ana", reviewDecision: nil, additions: 1, deletions: 0, checkCounts: nil),
        threads: threads,
    )
}

struct PullRequestStatusTests {
    @Test(arguments: [
        (MergeStateStatus.clean, PullRequestStatus.ready),
        (.unstable, .ready),
        (.hasHooks, .ready),
        (.behind, .behind),
        (.unknown, .checksPending),
        (.blocked, .blocked),
        (.dirty, .blocked),
    ])
    func everyMergeStateMapsToItsStatus(state: MergeStateStatus, expected: PullRequestStatus) {
        #expect(pullRequest(mergeState: state).status == expected)
    }

    @Test func theMergeStateTableCoversEveryValueGitHubSends() {
        #expect(MergeStateStatus.allCases.count == 7)
    }

    /// GitHub stops computing mergeability once a PR is merged or closed and reports it as unknown.
    @Test(arguments: [PullRequestState.merged, .closed])
    func aFinishedPullRequestOutranksEveryOtherField(state: PullRequestState) {
        let finished = pullRequest(
            state: state, isDraft: true, mergeable: .conflicting, mergeState: .unknown, checks: .failure,
            threads: ReviewThreadTally(unresolved: 2, unresolvedByBots: 1),
        )

        #expect(finished.status == (state == .merged ? .merged : .closed))
    }

    @Test func aDraftOutranksAMergeablePullRequest() {
        #expect(pullRequest(isDraft: true).status == .draft)
    }

    @Test func conflictsOutrankACleanMergeState() {
        #expect(pullRequest(mergeable: .conflicting).status == .conflicted)
    }

    @Test(arguments: [CheckState.failure, .error])
    func failingChecksOutrankACleanMergeState(checks: CheckState) {
        #expect(pullRequest(checks: checks).status == .checksFailing)
    }

    /// Expected means a required check is declared and has not reported yet.
    @Test(arguments: [CheckState.pending, .expected])
    func runningChecksOutrankACleanMergeState(checks: CheckState) {
        #expect(pullRequest(checks: checks).status == .checksPending)
    }

    /// A repository without CI reports no rollup, and pending would keep its PRs unready forever.
    @Test func aRepositoryWithoutCIIsStillReady() {
        #expect(pullRequest(checks: nil).status == .ready)
    }

    @Test(arguments: [
        (ReviewThreadTally?.none, PullRequestStatus.blocked),
        (ReviewThreadTally(unresolved: 0, unresolvedByBots: 0), .blocked),
        (ReviewThreadTally(unresolved: 3, unresolvedByBots: 2), .botComments),
        (ReviewThreadTally(unresolved: 1, unresolvedByBots: 0), .unresolvedComments),
    ])
    func aBlockedPullRequestReadsByItsUnresolvedThreads(threads: ReviewThreadTally?, expected: PullRequestStatus) {
        #expect(pullRequest(mergeState: .blocked, threads: threads).status == expected)
    }

    /// GitHub saying it can merge is the authority, whatever conversations are open.
    @Test func aCleanPullRequestIsReadyWhateverItsThreads() {
        #expect(pullRequest(threads: ReviewThreadTally(unresolved: 2, unresolvedByBots: 1)).status == .ready)
    }

    @Test func threadsAreNeededOnlyWhereTheStatusWouldReadThem() {
        #expect(pullRequest(mergeState: .blocked).needsThreads)
        #expect(pullRequest(mergeState: .dirty).needsThreads)
        #expect(!pullRequest().needsThreads)
        #expect(!pullRequest(isDraft: true, mergeState: .blocked).needsThreads)
        #expect(!pullRequest(mergeState: .blocked, checks: .pending).needsThreads)
        #expect(!pullRequest(state: .merged, mergeState: .blocked).needsThreads)
    }

    @Test func theOpenPullRequestOfABranchWinsOverANewerFinishedOne() {
        let open = pullRequest(number: 2, updatedAt: 10)
        let merged = pullRequest(number: 1, state: .merged, updatedAt: 20)

        #expect(PullRequest.current(of: [merged, open]) == open)
    }

    @Test func withoutAnOpenPullRequestTheNewestWins() {
        let closed = pullRequest(number: 1, state: .closed, updatedAt: 10)
        let merged = pullRequest(number: 2, state: .merged, updatedAt: 20)

        #expect(PullRequest.current(of: [closed, merged]) == merged)
        #expect(PullRequest.current(of: []) == nil)
    }

    /// The URL comes from a network reply, and only a GitHub page may open in the browser.
    @Test(arguments: ["http://github.com/o/r/pull/1", "https://github.com.evil.example/o/r/pull/1", "file:///etc/passwd", "javascript:alert(1)"])
    func onlyAGitHubPageOpensInTheBrowser(url: String) {
        #expect(pullRequest().webURL?.absoluteString == "https://github.com/o/r/pull/1")
        #expect(pullRequest(url: url).webURL == nil)
    }

    /// Colour is lost in monochrome and to some eyes, so every status needs its own shape and words.
    @Test func everyStatusHasItsOwnGlyphAndLabel() {
        let statuses = PullRequestStatus.allCases

        #expect(Set(statuses.map(\.glyph)).count == statuses.count)
        #expect(Set(statuses.map(\.label)).count == statuses.count)
        #expect(statuses.allSatisfy { !$0.label.isEmpty })
    }

    @Test func theTintsMatchTheReadinessColours() {
        #expect(PullRequestStatus.ready.tint == .green)
        #expect(PullRequestStatus.merged.tint == .purple)
        #expect(PullRequestStatus.checksFailing.tint == .red)
        #expect(PullRequestStatus.blocked.tint == .blue)
        #expect(PullRequestStatus.closed.tint == .gray)
        #expect(PullRequestStatus.draft.tint == .gray)
    }
}
