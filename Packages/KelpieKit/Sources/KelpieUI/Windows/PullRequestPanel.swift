import KelpieCore

/// What the inspector's Pull Request section shows for a space.
enum PullRequestPanel: Equatable {
    case absent(PullRequestAbsence)
    case shown(PullRequest, activity: PullRequestActivity?, problem: PullRequestError?)

    /// Activity is looked up by the pull request's ID, so a late reply for another space never draws here.
    static func resolve(
        _ space: Space,
        in workspace: Workspace,
        sidebar: (ProjectID) -> PullRequestRefresh?,
        activities: PullRequestActivityRefresh,
    ) -> PullRequestPanel {
        guard let project = workspace.project(of: space) else { return .absent(space == .orchestrator ? .orchestrator : .scratchpad) }
        guard let branch = workspace.worktree(of: space)?.branch else { return .absent(.noBranch) }
        guard let refresh = sidebar(project), refresh.hasAsked(branch) else { return .absent(.looking) }
        guard let pullRequest = refresh.pullRequests[branch] else {
            return .absent(refresh.lastError.map(PullRequestAbsence.unavailable) ?? .noPullRequest)
        }
        return .shown(pullRequest, activity: activities.activities[pullRequest.id], problem: activities.errors[pullRequest.id])
    }

    func snapshot(of space: Space) -> PullRequestPanelSnapshot {
        switch self {
        case let .absent(absence):
            PullRequestPanelSnapshot(space: space.argument, absence: absence.reason, message: absence.message)
        case let .shown(pullRequest, activity, problem):
            PullRequestPanelSnapshot(
                space: space.argument,
                id: pullRequest.id,
                number: pullRequest.number,
                isLoading: activity == nil && problem == nil,
                problem: problem?.description,
                activity: activity,
            )
        }
    }
}
