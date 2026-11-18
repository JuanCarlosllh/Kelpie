import AppKit
import KelpieCore

struct WorkerRowMenuItem: Equatable, Identifiable {
    enum Action: Equatable {
        case copy(String)
        case run(CommandDescriptor, [String: String])
    }

    let title: String
    let action: Action

    var id: String {
        title
    }

    var isCopy: Bool {
        if case .copy = action { true } else { false }
    }
}

extension WorkspaceModel {
    /// The issue and pull request come from the sidebar's rows, so the menu offers what the worktree's row offers.
    func menu(for worker: WorkerSnapshot) -> [WorkerRowMenuItem] {
        let space = Space.worktree(worker.worktree)
        let issue = jiraIssue(of: space)?.issue
        let target = ["space": space.argument]
        return [
            WorkerRowMenuItem(title: "Copy Branch", action: .copy(worker.branch)),
            issue.map { WorkerRowMenuItem(title: "Copy Issue Key", action: .copy($0.key.rawValue)) },
            issue.map { WorkerRowMenuItem(title: $0.openTitle, action: .run(.openJiraIssue, target)) },
            pullRequest(of: space).map { WorkerRowMenuItem(title: $0.openTitle, action: .run(.openPullRequest, target)) },
            WorkerRowMenuItem(title: "Show Worktree", action: .run(.selectTerminal, ["terminal": String(worker.terminal.rawValue)])),
        ].compactMap(\.self)
    }

    func perform(_ item: WorkerRowMenuItem) {
        switch item.action {
        case let .copy(text):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        case let .run(command, arguments):
            run(command, arguments)
        }
    }
}
