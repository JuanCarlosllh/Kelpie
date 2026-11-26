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
    /// The issue comes from the sidebar's row, and the pull requests are all those of the worker's task.
    func menu(for worker: WorkerSnapshot) -> [WorkerRowMenuItem] {
        let space = Space.worktree(worker.worktree)
        let issue = jiraIssue(of: space)?.issue
        let target = ["space": space.argument]
        let pullRequests = worker.everyPullRequest.map { pullRequest in
            WorkerRowMenuItem(
                title: "\(CommandDescriptor.openPullRequest.title) #\(pullRequest.number)\(pullRequest.project.map { " of \($0)" } ?? "")",
                action: .run(.openPullRequest, ["space": worker.space(of: pullRequest).argument, "number": String(pullRequest.number)]),
            )
        }
        return [
            WorkerRowMenuItem(title: "Copy Branch", action: .copy(worker.branch)),
            issue.map { WorkerRowMenuItem(title: "Copy Issue Key", action: .copy($0.key.rawValue)) },
            issue.map { WorkerRowMenuItem(title: $0.openTitle, action: .run(.openJiraIssue, target)) },
        ].compactMap(\.self) + pullRequests + [
            WorkerRowMenuItem(title: "Show Worktree", action: .run(.selectTerminal, ["terminal": String(worker.terminal.rawValue)])),
        ]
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
