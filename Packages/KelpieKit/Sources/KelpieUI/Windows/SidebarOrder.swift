import Foundation
import KelpieCore

extension WorkspaceModel {
    var shownProjects: [ShownProject] {
        projectOrder.arrange(projects, spaces: spaces(of:), activity: agents.mapValues(AgentLine.activity(of:)), pinned: pinnedSpaces)
    }

    /// The highlight needs its row, and a Deleting… row has no agents left.
    private var pinnedSpaces: Set<Space> {
        Set([selected] + repositories.values.flatMap(\.worktrees).filter(\.isDeleting).map { Space.worktree($0.path) })
    }
}

extension AgentLine {
    static func activity(of lines: [AgentLine]) -> SpaceActivity {
        SpaceActivity(isWaiting: lines.contains { $0.state == .waiting }, latest: lines.map(\.since).max() ?? .distantPast)
    }
}
