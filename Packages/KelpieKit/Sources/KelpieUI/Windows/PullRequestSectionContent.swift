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

    /// One check, or the checks that share a first word under a header that tallies them.
    struct Entry: Equatable, Identifiable {
        let row: Row
        var count: String?
        var members: [Row] = []

        var id: String {
            row.id
        }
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
    let checks: [Entry]
    let folded: [Entry]
    let moreChecks: String?
    let reviews: [Row]
    let threads: [Row]
    let moreThreads: String?

    init(_ activity: PullRequestActivity) {
        let families = Self.families(activity.orderedChecks)
        checks = families.filter { $0.contains(where: \.needsAttention) }.map(Self.entry)
        folded = families.filter { !$0.contains(where: \.needsAttention) }.map(Self.entry)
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

    /// A family sits where its worst check sorts, and its checks keep their order.
    private static func families(_ ordered: [PullRequestCheck]) -> [[PullRequestCheck]] {
        let shared = Dictionary(grouping: ordered) { firstWord(of: $0.name) }.filter { $0.key != nil && $0.value.count > 1 }
        var placed = Set<String>()
        return ordered.compactMap { check in
            guard let word = firstWord(of: check.name), let family = shared[word] else { return [check] }
            return placed.insert(word).inserted ? family : nil
        }
    }

    /// Split at whitespace only, so `ci_on_pr` stays apart from `ci/circleci: install`.
    private static func firstWord(of name: String) -> String? {
        let word = name.split(whereSeparator: \.isWhitespace).first?.trimmingCharacters(in: .punctuationCharacters)
        return word?.isEmpty == false ? word : nil
    }

    private static func entry(_ family: [PullRequestCheck]) -> Entry {
        guard family.count > 1, let word = firstWord(of: family[0].name) else { return Entry(row: row(family[0], named: family[0].name)) }
        let tally = Tally(family)
        return Entry(
            row: Row(id: "group-\(word)", symbol: tally.worst.symbol, text: word, detail: tally.detail, tint: tally.worst.tint, elapsed: tally.elapsed),
            count: "\(tally.passed)/\(family.count)",
            members: family.map { check in
                let rest = check.name.trimmingCharacters(in: .whitespaces).drop { !$0.isWhitespace }.drop(while: \.isWhitespace)
                return row(check, named: rest.isEmpty ? check.name : String(rest), among: family)
            },
        )
    }

    /// Required stays on every row of a group, because it decides whether the check can block the merge.
    private static func row(_ check: PullRequestCheck, named name: String, among family: [PullRequestCheck] = []) -> Row {
        let parts = [check.isRequired ? "Required" : nil, check.source, check.summary].compactMap(\.self)
        let isShared = { (part: KeyPath<PullRequestCheck, String?>) in
            family.count > 1 && family.allSatisfy { $0[keyPath: part] == check[keyPath: part] }
        }
        let shown = [check.isRequired ? "Required" : nil, isShared(\.source) ? nil : check.source, isShared(\.summary) ? nil : check.summary]
            .compactMap(\.self)
        return Row(
            id: check.id,
            symbol: check.outcome.symbol,
            text: name,
            detail: shown.isEmpty ? nil : shown.joined(separator: " · "),
            tint: check.outcome.tint,
            help: ([check.name] + parts).joined(separator: "\n"),
            elapsed: elapsed(of: check),
        )
    }

    private static func overview(of checks: [PullRequestCheck]) -> Overview? {
        guard !checks.isEmpty else { return nil }
        let tally = Tally(checks)
        return Overview(
            symbol: "\(tally.worst.symbol).fill",
            tint: tally.worst.tint,
            text: "\(tally.passed)/\(checks.count) passed",
            detail: tally.detail,
            elapsed: tally.elapsed,
            segments: CheckOutcome.allCases.compactMap { outcome in tally.counts[outcome].map { Segment(tint: outcome.tint, count: $0) } },
        )
    }

    /// What a set of checks adds up to, for the summary and for each group.
    private struct Tally {
        let counts: [CheckOutcome: Int]
        let worst: CheckOutcome
        let detail: String?
        let elapsed: Elapsed?

        var passed: Int {
            counts[.passed] ?? 0
        }

        init(_ checks: [PullRequestCheck]) {
            let counts = Dictionary(grouping: checks, by: \.outcome).mapValues(\.count)
            let details = [CheckOutcome.failing, .running, .skipped].compactMap { outcome in
                counts[outcome].map { "\($0) \(outcome.rawValue)" }
            }
            self.counts = counts
            worst = CheckOutcome.allCases.first { counts[$0] != nil } ?? .passed
            detail = details.isEmpty ? nil : details.joined(separator: ", ")
            let timed = checks.filter { PullRequestSectionContent.elapsed(of: $0) != nil }
            elapsed = PullRequestSectionContent.elapsed(
                from: timed.compactMap(\.startedAt).min(),
                to: timed.compactMap(\.completedAt).max(),
                isRunning: counts[.running] != nil,
            )
        }
    }

    private static func elapsed(of check: PullRequestCheck) -> Elapsed? {
        elapsed(from: check.startedAt, to: check.completedAt, isRunning: check.outcome == .running)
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
        var parts = [thread.line.map { "\(file):\($0)" } ?? file, thread.author ?? "ghost"]
        if thread.isByBot { parts.append("bot") }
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
