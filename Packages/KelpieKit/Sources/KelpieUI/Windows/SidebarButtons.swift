import KelpieCore
import SwiftUI

struct OpenPullRequestButton: View {
    let row: SidebarRow
    let model: WorkspaceModel

    var body: some View {
        if let pullRequest = row.pullRequest, let space = row.space {
            Button(pullRequest.openTitle) {
                model.run(.openPullRequest, ["space": space.argument])
            }
        }
    }
}

struct OpenJiraIssueButton: View {
    let row: SidebarRow
    let model: WorkspaceModel

    var body: some View {
        if let jira = row.jiraIssue, let space = row.space {
            Button(jira.issue.openTitle) {
                model.run(.openJiraIssue, ["space": space.argument])
            }
        }
    }
}

struct RemoveProjectButton: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.removeProject.title) {
            model.removeProject(project.id)
        }
    }
}

/// A worktree among several marked ones deletes them all, as Finder acts on every selected file.
struct DeleteWorktreeButton: View {
    let path: String
    let marked: [String]
    let model: WorkspaceModel

    var body: some View {
        if marked.count > 1, marked.contains(path) {
            Button("Delete \(marked.count) Worktrees…", role: .destructive) {
                model.deleteWorktrees(marked)
            }
        } else {
            Button(CommandDescriptor.deleteWorktree.title, role: .destructive) {
                model.deleteWorktree(path)
            }
        }
    }
}

/// Outside the project tree no header shows, so the base row offers what the header does.
struct ProjectButtons: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.createWorktree.title) { model.createWorktree(in: project.id) }
        RemoveProjectButton(project: project, model: model)
    }
}

/// The header's hover button creates a worktree, so its menu offers that too.
struct ProjectHeaderButtons: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.createWorktree.title) { model.createWorktree(in: project.id) }
        Divider()
        ProjectColorMenu(project: project, model: model)
        RemoveProjectButton(project: project, model: model)
    }
}
