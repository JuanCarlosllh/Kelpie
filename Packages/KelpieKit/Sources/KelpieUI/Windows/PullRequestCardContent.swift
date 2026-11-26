import Foundation
import KelpieCore

/// The text of the pull request card. Plain Strings, so a number is never grouped by locale.
struct PullRequestCardContent: Equatable {
    struct Line: Equatable {
        let symbol: String
        let text: String
        let tint: StatusTint
    }

    let reference: String
    let checks: Line?
    let review: Line?
    let threads: Line?
    let branch: String

    init(_ pullRequest: PullRequest) {
        let details = pullRequest.details
        reference = "#\(pullRequest.number) · \(details.repository)"
        checks = details.checkCounts.flatMap(Self.checks)
        review = details.reviewDecision.map(Self.review)
        threads = pullRequest.threads.flatMap(Self.threads)
        branch = "into \(details.baseBranch) · +\(details.additions) \u{2212}\(details.deletions)"
    }

    /// Relative to now, so views build it when they draw.
    static func byline(_ pullRequest: PullRequest) -> String {
        let updated = "updated \(pullRequest.updatedAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))"
        return pullRequest.details.author.map { "\($0) · \(updated)" } ?? updated
    }

    private static func checks(_ counts: CheckCounts) -> Line? {
        let isGreen = counts.failed == 0 && counts.pending == 0 && counts.passed > 0
        let parts = [
            (counts.failed, "failing"),
            (counts.pending, "running"),
            (counts.passed, isGreen ? "\(counts.passed == 1 ? "check" : "checks") passed" : "passed"),
            (counts.skipped, "skipped"),
        ].filter { $0.0 > 0 }
        guard !parts.isEmpty else { return nil }
        let text = parts.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
        if counts.failed > 0 { return Line(symbol: "xmark.circle", text: text, tint: .red) }
        if counts.pending > 0 { return Line(symbol: "clock", text: text, tint: .yellow) }
        if counts.passed > 0 { return Line(symbol: "checkmark.circle", text: text, tint: .green) }
        return Line(symbol: "minus.circle", text: text, tint: .gray)
    }

    private static func review(_ decision: ReviewDecision) -> Line {
        switch decision {
        case .approved: Line(symbol: "checkmark.circle", text: "Approved", tint: .green)
        case .changesRequested: Line(symbol: "exclamationmark.bubble", text: "Changes requested", tint: .orange)
        case .reviewRequired: Line(symbol: "eye", text: "Review required", tint: .blue)
        }
    }

    private static func threads(_ tally: ReviewThreadTally) -> Line? {
        guard tally.unresolved > 0 else { return nil }
        let count = "\(tally.unresolved) unresolved \(tally.unresolved == 1 ? "comment" : "comments")"
        let byBots = tally.unresolvedByBots == 1 ? "1 by a bot" : "\(tally.unresolvedByBots) by bots"
        let text = tally.unresolvedByBots > 0 ? "\(count), \(byBots)" : count
        return Line(symbol: "text.bubble", text: text, tint: .orange)
    }
}
