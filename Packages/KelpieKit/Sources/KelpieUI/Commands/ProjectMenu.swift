import KelpieCore
import SwiftUI

/// The project actions of the sidebar's menus, acting on the selected space. New Worktree… stays enabled for its key, as Go does.
struct ProjectMenu: Commands {
    let model: WorkspaceModel
    let window: @MainActor () -> MainWindow

    var body: some Commands {
        CommandMenu("Project") {
            Button(CommandDescriptor.createWorktree.title) { window().createWorktreeFromMenu() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button(CommandDescriptor.deleteWorktree.title) { window().confirmDeletion(of: worktree ?? "") }
                .disabled(worktree == nil)
            Button(CommandDescriptor.removeProject.title) { project.map { window().confirmRemoval(of: $0) } }
                .disabled(project == nil)
            Divider()
            Button(model.pullRequest(of: model.selected)?.openTitle ?? CommandDescriptor.openPullRequest.title) {
                window().run(.openPullRequest, ["space": model.selected.argument])
            }
            .disabled(model.pullRequest(of: model.selected) == nil)
            Button("Review Branch") { window().toggleBranchReview() }
                .disabled(project == nil)
        }
    }

    private var project: ProjectID? {
        SidebarRow.owner(of: model.selected, in: model)
    }

    private var worktree: String? {
        model.selected.worktreePath
    }
}

extension MainWindow {
    func createWorktreeFromMenu() {
        guard let project = workspace.project(of: workspace.selected) else { return NSSound.beep() }
        chooseWorktree(in: project)
    }
}
