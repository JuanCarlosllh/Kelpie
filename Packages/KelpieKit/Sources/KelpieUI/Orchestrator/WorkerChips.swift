import KelpieCore
import SwiftUI

/// The Jira issue and the pull requests of a worker's task, each one click from its page.
/// Several pull requests share one chip that counts them by status, and its popover lists them.
struct WorkerChips: View {
    let space: Space
    let pullRequests: [PullRequest]
    /// A companion's pull request opens from the companion's space.
    var spaces: [String: Space] = [:]
    let model: WorkspaceModel

    var body: some View {
        let jira = model.jiraIssue(of: space)
        if jira != nil || !pullRequests.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { chips(jira) }
                VStack(alignment: .leading, spacing: 4) { chips(jira) }
            }
        }
    }

    @ViewBuilder private func chips(_ jira: JiraRowIssue?) -> some View {
        if let jira { jiraChip(jira) }
        if pullRequests.count > 1 {
            PullRequestsChip(pullRequests: pullRequests, space: space, spaces: spaces, model: model)
        } else if let pullRequest = pullRequests.first {
            PullRequestChip(pullRequest: pullRequest, space: spaces[pullRequest.id] ?? space, model: model)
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
        Button { model.run(.openPullRequest, pullRequest.target(in: space)) } label: {
            HStack(spacing: 5) {
                StatusGlyphView(glyph: status.glyph).frame(width: 12, height: 12).foregroundStyle(tint)
                Text(verbatim: "#\(pullRequest.number)").monospacedDigit()
                Text(status.label)
            }
            .chip(tint: tint)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .help(pullRequest.openTitle)
        .accessibilityLabel(pullRequest.spoken)
        .accessibilityHint("Opens the pull request")
    }
}

/// A button, not a menu, because a macOS menu's label drops the coloured glyphs.
private struct PullRequestsChip: View {
    let pullRequests: [PullRequest]
    let space: Space
    let spaces: [String: Space]
    let model: WorkspaceModel
    @State private var isListing = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tally = IssuePullRequests.tally(pullRequests)
        Button { isListing.toggle() } label: {
            HStack(spacing: 8) {
                ForEach(tally, id: \.status) { count in
                    HStack(spacing: 3) {
                        StatusGlyphView(glyph: count.status.glyph).frame(width: 12, height: 12).foregroundStyle(tint(count.status))
                        Text(verbatim: "\(count.count)").monospacedDigit()
                    }
                }
            }
            .chip(tint: .gray)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .popover(isPresented: $isListing, arrowEdge: .bottom) {
            PullRequestList(pullRequests: pullRequests) { pullRequest in
                isListing = false
                model.run(.openPullRequest, pullRequest.target(in: spaces[pullRequest.id] ?? space))
            }
        }
        .help("\(spoken(tally)). Click to list them.")
        .accessibilityLabel(spoken(tally))
        .accessibilityHint("Lists the pull requests")
    }

    private func tint(_ status: PullRequestStatus) -> Color {
        status.tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
    }

    private func spoken(_ tally: [StatusCount]) -> String {
        "\(pullRequests.count) pull requests: " + tally.map { "\($0.count) \($0.status.label.lowercased())" }.joined(separator: ", ")
    }
}

private struct PullRequestList: View {
    let pullRequests: [PullRequest]
    let open: (PullRequest) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(pullRequests, id: \.id) { pullRequest in
                let status = pullRequest.status
                Button { open(pullRequest) } label: {
                    HStack(spacing: 6) {
                        StatusGlyphView(glyph: status.glyph)
                            .frame(width: 12, height: 12)
                            .foregroundStyle(status.tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased))
                        Text(verbatim: "#\(pullRequest.number)").monospacedDigit().fontWeight(.semibold)
                        Text(status.label).foregroundStyle(.secondary)
                        Text(pullRequest.title).lineLimit(1).truncationMode(.tail)
                    }
                    .font(.callout)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .linkPointer()
                .help(pullRequest.openTitle)
                .accessibilityLabel("\(pullRequest.spoken), \(pullRequest.title)")
                .accessibilityHint("Opens the pull request")
            }
        }
        .padding(8)
        .frame(width: 460)
    }
}

/// Plain Strings, because a localized text would group the number by locale, as #2.124.
private extension PullRequest {
    var spoken: String {
        "Pull request \(number), \(status.label)"
    }

    func target(in space: Space) -> [String: String] {
        ["space": space.argument, "number": String(number)]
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
