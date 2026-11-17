import KelpieCore
import SwiftUI

/// The Jira issue and the pull request of a worker's worktree, each one click from its page.
struct WorkerChips: View {
    let space: Space
    let model: WorkspaceModel

    var body: some View {
        let jira = model.jiraIssue(of: space)
        let pullRequest = model.pullRequest(of: space)
        if jira != nil || pullRequest != nil {
            HStack(spacing: 6) {
                if let jira { jiraChip(jira) }
                if let pullRequest { PullRequestChip(pullRequest: pullRequest, space: space, model: model) }
            }
        }
    }

    private func jiraChip(_ jira: JiraRowIssue) -> some View {
        Button { model.run(.openJiraIssue, ["space": space.argument]) } label: {
            HStack(spacing: 5) {
                JiraIssueIcon(jira: jira).frame(width: 12, height: 12)
                Text(jira.issue.status)
            }
            .chip(tint: jira.issue.category.tint)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .help(jira.issue.openTitle)
        .accessibilityLabel("\(jira.issue.key.rawValue), \(jira.issue.status)")
        .accessibilityHint("Opens the issue in Jira")
    }
}

private struct PullRequestChip: View {
    let pullRequest: PullRequest
    let space: Space
    let model: WorkspaceModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let status = pullRequest.status
        let tint = status.tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
        Button { model.run(.openPullRequest, ["space": space.argument]) } label: {
            HStack(spacing: 5) {
                StatusGlyphView(glyph: status.glyph).frame(width: 12, height: 12).foregroundStyle(tint)
                Text("#\(pullRequest.number)").monospacedDigit()
                Text(status.label)
            }
            .chip(tint: tint)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .help("Open pull request #\(pullRequest.number)")
        .accessibilityLabel("Pull request \(pullRequest.number), \(status.label)")
        .accessibilityHint("Opens the pull request")
    }
}

private extension View {
    func chip(tint: Color) -> some View {
        font(.caption)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: .rect(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(tint.opacity(0.35)))
    }
}

private extension IssueStatusCategory {
    var tint: Color {
        switch self {
        case .toDo, .unknown: .gray
        case .inProgress: .blue
        case .done: .green
        }
    }
}
