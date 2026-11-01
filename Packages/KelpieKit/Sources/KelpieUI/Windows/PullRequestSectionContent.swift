import KelpieCore

/// The text of the inspector's Pull Request section, built once so the view and the tests read the same words.
struct PullRequestSectionContent: Equatable {
    struct Row: Equatable, Identifiable {
        let id: String
        let symbol: String
        let text: String
        let detail: String?
        let tint: StatusTint
        var help: String?
    }

    let checks: [Row]
    let folded: [Row]
    let foldedSummary: String?
    let moreChecks: String?
    let reviews: [Row]
    let threads: [Row]
    let moreThreads: String?

    init(_ activity: PullRequestActivity) {
        let ordered = activity.orderedChecks
        checks = ordered.filter(\.needsAttention).map(Self.row)
        folded = ordered.filter { !$0.needsAttention }.map(Self.row)
        foldedSummary = Self.summary(of: activity.checks)
        moreChecks = activity.moreChecks > 0 ? "\(activity.moreChecks) more on GitHub" : nil
        reviews = activity.reviews.map(Self.row) + activity.requested.map(Self.requested)
        threads = activity.threads.map(Self.row)
        moreThreads = activity.hasMoreThreads ? "More threads on GitHub" : nil
    }

    private static func row(_ check: PullRequestCheck) -> Row {
        let (symbol, tint): (String, StatusTint) = switch check.outcome {
        case .failing: ("xmark.circle", .red)
        case .running: ("clock", .yellow)
        case .passed: ("checkmark.circle", .green)
        case .skipped: ("minus.circle", .gray)
        }
        return Row(id: check.id, symbol: symbol, text: check.name, detail: check.isRequired ? "Required" : nil, tint: tint)
    }

    private static func summary(of checks: [PullRequestCheck]) -> String? {
        let parts = [
            (checks.count { $0.outcome == .passed }, "passed"),
            (checks.count { $0.outcome == .skipped }, "skipped"),
        ].filter { $0.0 > 0 }
        return parts.isEmpty ? nil : parts.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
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
