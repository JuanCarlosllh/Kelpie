import KelpieCore
@testable import KelpieUI
import Testing

struct PullRequestCardContentTests {
    typealias Line = PullRequestCardContent.Line

    @Test func theReferenceNeverGroupsTheNumberByLocale() {
        #expect(PullRequestCardContent(pullRequest(1204)).reference == "#1204 · acme/app")
    }

    /// The worst bucket leads and sets the colour, so a red check is never hidden behind a long green count.
    @Test(arguments: [
        (CheckCounts(passed: 6), Line(symbol: "checkmark.circle", text: "6 checks passed", tint: .green)),
        (CheckCounts(passed: 1), Line(symbol: "checkmark.circle", text: "1 check passed", tint: .green)),
        (CheckCounts(passed: 5, skipped: 1), Line(symbol: "checkmark.circle", text: "5 checks passed, 1 skipped", tint: .green)),
        (CheckCounts(passed: 3, failed: 1, pending: 2), Line(symbol: "xmark.circle", text: "1 failing, 2 running, 3 passed", tint: .red)),
        (CheckCounts(passed: 4, pending: 2), Line(symbol: "clock", text: "2 running, 4 passed", tint: .yellow)),
        (CheckCounts(skipped: 2), Line(symbol: "minus.circle", text: "2 skipped", tint: .gray)),
    ])
    func checksLeadWithTheWorstBucket(counts: CheckCounts, line: Line) {
        #expect(PullRequestCardContent(pullRequest(1, details: details(checks: counts))).checks == line)
    }

    @Test(arguments: [nil, CheckCounts()])
    func aPullRequestWithoutChecksHasNoChecksLine(counts: CheckCounts?) {
        #expect(PullRequestCardContent(pullRequest(1, details: details(checks: counts))).checks == nil)
    }

    @Test(arguments: [
        (ReviewDecision?.some(.approved), Line?.some(Line(symbol: "checkmark.circle", text: "Approved", tint: .green))),
        (.changesRequested, Line(symbol: "exclamationmark.bubble", text: "Changes requested", tint: .orange)),
        (.reviewRequired, Line(symbol: "eye", text: "Review required", tint: .blue)),
        (nil, nil),
    ])
    func theReviewLineFollowsTheDecision(review: ReviewDecision?, line: Line?) {
        #expect(PullRequestCardContent(pullRequest(1, details: details(review: review))).review == line)
    }

    /// Threads are only read for blocked pull requests, so unknown must not read as none.
    @Test(arguments: [
        (ReviewThreadTally?.some(ReviewThreadTally(unresolved: 3, unresolvedByBots: 1)), "3 unresolved comments, 1 by a bot"),
        (ReviewThreadTally(unresolved: 4, unresolvedByBots: 2), "4 unresolved comments, 2 by bots"),
        (ReviewThreadTally(unresolved: 1, unresolvedByBots: 0), "1 unresolved comment"),
        (ReviewThreadTally(unresolved: 0, unresolvedByBots: 0), nil),
        (nil, nil),
    ])
    func unresolvedThreadsShowOnlyWhenKnown(threads: ReviewThreadTally?, text: String?) {
        let line = PullRequestCardContent(pullRequest(1, threads: threads)).threads

        #expect(line?.text == text)
        #expect(line.map { $0.tint == .orange } ?? true)
    }

    @Test func theBranchLineGivesTheBaseAndTheLineCounts() {
        #expect(PullRequestCardContent(pullRequest(1, details: details(additions: 471, deletions: 4))).branch == "into main · +471 \u{2212}4")
    }
}
