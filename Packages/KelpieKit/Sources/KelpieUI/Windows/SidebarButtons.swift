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

struct DeleteWorktreeButton: View {
    let path: String
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.deleteWorktree.title, role: .destructive) {
            model.deleteWorktree(path)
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
