import AppKit
import KelpieCore
import SwiftUI

/// The issue type icon before a branch. A click opens the issue, and VoiceOver gets it as a row action instead.
struct JiraIssueBadge: View {
    let jira: JiraRowIssue
    let space: Space
    let model: WorkspaceModel

    var body: some View {
        Button {
            model.run(.openJiraIssue, ["space": space.argument])
        } label: {
            JiraIssueIcon(jira: jira)
                .frame(width: 14, height: 14)
        }
        .buttonStyle(.borderless)
        .linkPointer()
        .help(jira.issue.help)
        .accessibilityHidden(true)
    }
}

/// Jira's own icon for the issue type, or a ticket symbol before it loads.
struct JiraIssueIcon: View {
    let jira: JiraRowIssue

    var body: some View {
        if let image = jira.icon {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            Image(systemName: "ticket")
                .foregroundStyle(.secondary)
        }
    }
}

extension JiraIssue {
    var help: String {
        "\(key.rawValue): \(summary) — \(status)"
    }

    var openTitle: String {
        "\(CommandDescriptor.openJiraIssue.title) \(key.rawValue)"
    }
}
