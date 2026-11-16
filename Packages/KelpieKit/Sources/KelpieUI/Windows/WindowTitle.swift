import AppKit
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

extension NSWindow {
    /// Setting an equal title still makes AppKit lay out the toolbar.
    func show(_ shown: WindowTitle) {
        if title != shown.title { title = shown.title }
        if subtitle != shown.subtitle { subtitle = shown.subtitle }
    }
}

extension WorkspaceModel {
    /// An observed property tells its views of every assignment, also of an equal value.
    func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<WorkspaceModel, Value>, to value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
