import KelpieCore

/// What the inspector's Source Control section shows for a space.
enum SourceControlPanel: Equatable {
    case absent(SourceControlAbsence)
    case shown(SpaceChanges, problem: ChangeError?)

    static func resolve(_ space: Space, refresh: SourceControlRefresh) -> SourceControlPanel {
        guard space != .scratchpad else { return .absent(.scratchpad) }
        guard space != .orchestrator else { return .absent(.orchestrator) }
        let error = refresh.errors[space]
        guard let changes = refresh.changes[space] else {
            switch error {
            case .none: return .absent(.looking)
            case .notRepository?: return .absent(.notRepository)
            case .noCommits?: return .absent(.noCommits)
            case let error?: return .absent(.unavailable(error))
            }
        }
        return .shown(changes, problem: error)
    }

    func snapshot(of space: Space) -> SourceControlPanelSnapshot {
        switch self {
        case let .absent(absence):
            SourceControlPanelSnapshot(space: space.argument, absence: absence.reason, message: absence.message)
        case let .shown(changes, problem):
            SourceControlPanelSnapshot(
                space: space.argument,
                head: changes.head,
                branch: changes.branch,
                base: changes.base?.name,
                problem: problem?.description,
                uncommitted: ChangeList(changes.uncommitted),
                commits: changes.commits,
                moreCommits: changes.commitCount - changes.commits.count,
                branchFiles: ChangeList(changes.branchFiles),
                operation: changes.operation,
            )
        }
    }
}
