import Foundation
import KelpieCore

struct WindowTitle: Equatable {
    let title: String
    let subtitle: String
}

extension WindowTitle {
    init(of space: Space, in workspace: Workspace) {
        let project = workspace.project(of: space).flatMap { workspace.project($0) }
        switch space {
        case .orchestrator:
            self.init(title: "Orchestrator", subtitle: "")
        case .scratchpad:
            self.init(title: "Scratchpad", subtitle: "")
        case let .project(id):
            self.init(title: project?.name ?? "Scratchpad", subtitle: workspace.base(of: id)?.checkout ?? "")
        case let .worktree(path):
            let worktree = project.flatMap { workspace.worktrees(of: $0.id).first { $0.path == path } }
            self.init(title: "\(project?.name ?? "")/\(URL(fileURLWithPath: path).lastPathComponent)", subtitle: worktree?.checkout ?? "")
        }
    }
}
