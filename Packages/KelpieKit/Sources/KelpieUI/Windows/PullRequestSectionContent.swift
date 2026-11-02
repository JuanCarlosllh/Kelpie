import Foundation
import KelpieCore

/// The text of the inspector's Pull Request section, built once so the view and the tests read the same words.
struct PullRequestSectionContent: Equatable {
    /// A run still going counts up from its start while the view shows it.
    enum Elapsed: Equatable {
        case took(String)
        case since(Date)
    }

    struct Row: Equatable, Identifiable {
        let id: String
        let symbol: String
        let text: String
        let detail: String?
        let tint: StatusTint
        var help: String?
        var elapsed: Elapsed?
    }

    struct Segment: Equatable {
        let tint: StatusTint
        let count: Int
    }

    struct Overview: Equatable {
        let symbol: String
        let tint: StatusTint
        let text: String
        let detail: String?
        let elapsed: Elapsed?
        let segments: [Segment]
    }

    let overview: Overview?
    let checks: [Row]
    let folded: [Row]
    let moreChecks: String?
    let reviews: [Row]
    let threads: [Row]
    let moreThreads: String?

    init(_ activity: PullRequestActivity) {
        let ordered = activity.orderedChecks
        checks = ordered.filter(\.needsAttention).map(Self.row)
        folded = ordered.filter { !$0.needsAttention }.map(Self.row)
        overview = Self.overview(of: activity.checks)
        moreChecks = activity.moreChecks > 0 ? "\(activity.moreChecks) more on GitHub" : nil
        reviews = activity.reviews.map(Self.row) + activity.requested.map(Self.requested)
        threads = activity.threads.map(Self.row)
        moreThreads = activity.hasMoreThreads ? "More threads on GitHub" : nil
    }

    /// GitHub's style, with plain digits so a number is never grouped by locale. Under a second is no time.
    static func took(_ seconds: TimeInterval) -> String? {
        let total = Int(seconds.rounded())
        guard total >= 1 else { return nil }
        let (hours, minutes) = (total / 3600, total % 3600 / 60)
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return minutes > 0 ? "\(minutes)m \(total % 60)s" : "\(total % 60)s"
    }

    private static func row(_ check: PullRequestCheck) -> Row {
        let parts = [check.isRequired ? "Required" : nil, check.source, check.summary].compactMap(\.self)
        return Row(
            id: check.id,
            symbol: check.outcome.symbol,
            text: check.name,
            detail: parts.isEmpty ? nil : parts.joined(separator: " · "),
            tint: check.outcome.tint,
            help: ([check.name] + parts).joined(separator: "\n"),
            elapsed: elapsed(from: check.startedAt, to: check.completedAt, isRunning: check.outcome == .running),
        )
    }

    private static func overview(of checks: [PullRequestCheck]) -> Overview? {
        guard !checks.isEmpty else { return nil }
        let counts = Dictionary(grouping: checks, by: \.outcome).mapValues(\.count)
        let worst = CheckOutcome.allCases.first { counts[$0] != nil } ?? .passed
        let details = [CheckOutcome.failing, .running, .skipped].compactMap { outcome in
            counts[outcome].map { "\($0) \(outcome.rawValue)" }
        }
        return Overview(
            symbol: "\(worst.symbol).fill",
            tint: worst.tint,
            text: "\(counts[.passed] ?? 0)/\(checks.count) passed",
            detail: details.isEmpty ? nil : details.joined(separator: ", "),
            elapsed: elapsed(
                from: checks.compactMap(\.startedAt).min(),
                to: checks.compactMap(\.completedAt).max(),
                isRunning: counts[.running] != nil,
            ),
            segments: CheckOutcome.allCases.compactMap { outcome in counts[outcome].map { Segment(tint: outcome.tint, count: $0) } },
        )
    }

    private static func elapsed(from start: Date?, to end: Date?, isRunning: Bool) -> Elapsed? {
        guard let start else { return nil }
        if isRunning { return .since(start) }
        return end.flatMap { took($0.timeIntervalSince(start)) }.map(Elapsed.took)
    }

    private static func row(_ review: PullRequestReview) -> Row {
        switch review.verdict {
        case .approved:
            Row(id: "review-\(review.login)", symbol: "checkmark.circle", text: review.login, detail: "Approved", tint: .green)
        case .changesRequested:
            Row(id: "review-\(review.login)", symbol: "exclamationmark.bubble", text: review.login, detail: "Changes requested", tint: .orange)
        }
    }

    private static func requested(_ name: String) -> Row {
        Row(id: "requested-\(name)", symbol: "eye", text: name, detail: "Requested", tint: .blue)
    }

    private static func row(_ thread: PullRequestThread) -> Row {
        let file = thread.path.split(separator: "/").last.map(String.init) ?? thread.path
        var parts = [thread.line.map { "\(file):\($0)" } ?? file, thread.isByBot ? "Octo" : thread.author ?? "ghost"]
        if thread.isOutdated { parts.append("outdated") }
        if thread.isFileLevel { parts.append("file") }
        return Row(id: thread.id, symbol: "text.bubble", text: parts.joined(separator: " · "), detail: thread.excerpt, tint: .orange, help: thread.path)
    }
}

private extension PullRequestCheck {
    var needsAttention: Bool {
        outcome == .failing || outcome == .running
    }
}

private extension CheckOutcome {
    var symbol: String {
        switch self {
        case .failing: "xmark.circle"
        case .running: "clock"
        case .passed: "checkmark.circle"
        case .skipped: "minus.circle"
        }
    }

    var tint: StatusTint {
        switch self {
        case .failing: .red
        case .running: .yellow
        case .passed: .green
        case .skipped: .gray
        }
    }
}
