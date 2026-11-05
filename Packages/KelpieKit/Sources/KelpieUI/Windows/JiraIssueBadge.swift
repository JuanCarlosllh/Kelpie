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
            icon
                .frame(width: 14, height: 14)
        }
        .buttonStyle(.borderless)
        .clickable()
        .help(jira.issue.help)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var icon: some View {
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
