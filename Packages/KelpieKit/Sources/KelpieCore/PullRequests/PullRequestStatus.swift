/// PRMaster's readiness rules, with merged and closed ahead of them.
public enum PullRequestStatus: String, Codable, Sendable, CaseIterable {
    case merged, closed, draft, conflicted, checksFailing, checksPending, behind, botComments, unresolvedComments, blocked, ready

    /// The earlier a condition appears, the more it dominates. Checks outrank merge state, so a red PR never reads as merely blocked.
    public static func evaluate(_ pullRequest: PullRequest) -> Self {
        let status = ignoringThreads(pullRequest)
        guard status == .blocked, let threads = pullRequest.threads else { return status }
        if threads.unresolvedByBots > 0 { return .botComments }
        if threads.unresolvedByOthers > 0 { return .unresolvedComments }
        return .blocked
    }

    static func ignoringThreads(_ pullRequest: PullRequest) -> Self {
        switch pullRequest.state {
        case .merged: return .merged
        case .closed: return .closed
        case .open: break
        }
        if pullRequest.isDraft { return .draft }
        if pullRequest.mergeable == .conflicting { return .conflicted }
        return checks(pullRequest.checks) ?? merge(pullRequest.mergeState)
    }

    private static func checks(_ checks: CheckState?) -> Self? {
        switch checks {
        case .failure, .error: .checksFailing
        case .pending, .expected: .checksPending
        case .success, nil: nil
        }
    }

    private static func merge(_ state: MergeStateStatus) -> Self {
        switch state {
        case .clean, .unstable, .hasHooks: .ready
        case .behind: .behind
        // GitHub recomputes mergeability after every push.
        case .unknown: .checksPending
        case .blocked, .dirty: .blocked
        }
    }
}

public enum StatusTint: Sendable, Equatable, CaseIterable {
    case green, yellow, blue, red, orange, purple, gray
}

public enum StatusGlyph: String, Sendable, CaseIterable {
    case ready, behind, waiting, pending, failing, conflicted, draft, bot, comments, merged, closed
}

public extension PullRequestStatus {
    var glyph: StatusGlyph {
        switch self {
        case .merged: .merged
        case .closed: .closed
        case .draft: .draft
        case .conflicted: .conflicted
        case .checksFailing: .failing
        case .checksPending: .pending
        case .behind: .behind
        case .botComments: .bot
        case .unresolvedComments: .comments
        case .blocked: .waiting
        case .ready: .ready
        }
    }

    var tint: StatusTint {
        switch self {
        case .merged: .purple
        case .ready: .green
        case .closed, .draft: .gray
        case .conflicted, .botComments, .unresolvedComments: .orange
        case .checksFailing: .red
        case .checksPending, .behind: .yellow
        case .blocked: .blue
        }
    }

    /// Doubles as the accessibility label, so it reads on its own.
    var label: String {
        switch self {
        case .merged: "Merged"
        case .closed: "Closed"
        case .draft: "Draft"
        case .conflicted: "Merge conflicts"
        case .checksFailing: "Checks failing"
        case .checksPending: "Checks running"
        case .behind: "Behind base branch"
        case .botComments: "Bot comments"
        case .unresolvedComments: "Unresolved comments"
        case .blocked: "Waiting for review"
        case .ready: "Ready to merge"
        }
    }
}
