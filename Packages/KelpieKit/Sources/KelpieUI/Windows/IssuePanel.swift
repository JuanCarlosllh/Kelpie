import KelpieCore

/// What the inspector's Issue section shows for a space.
enum IssuePanel: Equatable {
    case absent(IssueAbsence)
    /// `details` is nil until the tracker first answers; the summary from the sidebar shows meanwhile.
    case shown(tracker: String, IssueSummary, details: IssueDetails?, problem: IssueError?)

    /// Details are looked up by tracker and key, so a late reply for another issue never draws here.
    static func resolve(
        _ space: Space,
        in workspace: Workspace,
        branchIssue: (String) -> BranchIssue,
        details: IssueDetailsRefresh,
    ) -> IssuePanel {
        guard workspace.project(of: space) != nil else { return .absent(space == .orchestrator ? .orchestrator : .scratchpad) }
        guard let branch = workspace.worktree(of: space)?.branch else { return .absent(.noBranch) }
        switch branchIssue(branch) {
        case .none: return .absent(.noIssue)
        case .looking: return .absent(.looking)
        case let .notConfigured(message, settings): return .absent(.notConfigured(message: message, settings: settings))
        case let .unavailable(message): return .absent(.unavailable(message))
        case let .found(tracker, summary):
            let reference = IssueReference(tracker: tracker, key: summary.key)
            return .shown(tracker: tracker, summary, details: details.details[reference], problem: details.errors[reference])
        }
    }

    var reference: IssueReference? {
        guard case let .shown(tracker, summary, _, _) = self else { return nil }
        return IssueReference(tracker: tracker, key: summary.key)
    }

    func snapshot(of space: Space) -> IssuePanelSnapshot {
        switch self {
        case let .absent(absence):
            IssuePanelSnapshot(space: space.argument, absence: absence.reason, message: absence.message)
        case let .shown(tracker, summary, details, problem):
            IssuePanelSnapshot(
                space: space.argument,
                tracker: tracker,
                key: summary.key,
                isLoading: details == nil && problem == nil,
                problem: problem?.description,
                issue: details,
            )
        }
    }
}
