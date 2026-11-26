import KelpieCore
import SwiftUI

/// The folder name, and below it the branch with the status of its pull request, as Orca shows them.
struct WorktreeRowView: View {
    let row: WorktreeRow
    let model: WorkspaceModel
    /// Set outside the project tree, where rows from different projects mix.
    let project: String?

    var body: some View {
        if isOneLine {
            oneLine
        } else {
            twoLines
        }
    }

    /// In the tree a worktree named after its branch would show the name twice, so the badges join the name.
    private var isOneLine: Bool {
        project == nil && row.name == row.detail && !row.isDeleting && !isChecking
    }

    private var oneLine: some View {
        Label {
            HStack(spacing: 6) {
                SearchHighlightedText(row.name)
                    .foregroundStyle(isDimmed ? .secondary : .primary)
                Spacer(minLength: 0)
                if let worker { WorkerMark(step: worker.step) }
                if let jira = row.jiraIssue { JiraIssueBadge(jira: jira, space: .worktree(row.path), model: model) }
                if let pullRequest = row.pullRequest { PullRequestBadge(pullRequest: pullRequest, space: .worktree(row.path), model: model) }
                if let homes { CompanionMark(homes: homes) }
            }
        } icon: {
            Image(systemName: row.isMissing ? "exclamationmark.triangle" : "arrow.triangle.branch")
                .foregroundStyle(isDimmed ? .secondary : .primary)
        }
        .help(help)
    }

    private var twoLines: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    SearchHighlightedText(row.name)
                        .foregroundStyle(isDimmed ? .secondary : .primary)
                    if let worker {
                        Spacer(minLength: 0)
                        WorkerMark(step: worker.step)
                    }
                }
                HStack(spacing: 6) {
                    if let jira = row.jiraIssue, !row.isDeleting {
                        JiraIssueBadge(jira: jira, space: .worktree(row.path), model: model)
                    }
                    SearchHighlightedText(row.isDeleting ? "Deleting…" : isChecking ? "Checking…" : detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if row.isDeleting || isChecking {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let pullRequest = row.pullRequest {
                        PullRequestBadge(pullRequest: pullRequest, space: .worktree(row.path), model: model)
                    }
                    if let homes, !row.isDeleting { CompanionMark(homes: homes) }
                }
            }
        } icon: {
            Image(systemName: row.isMissing ? "exclamationmark.triangle" : "arrow.triangle.branch")
                .foregroundStyle(isDimmed ? .secondary : .primary)
        }
        .padding(.vertical, 6)
        .help(help)
    }

    private var worker: WorkerSnapshot? {
        row.isDeleting ? nil : model.worker(in: .worktree(row.path))
    }

    private var homes: [CompanionHome]? {
        model.companionHomes[.worktree(row.path)]
    }

    private var detail: String {
        project.map { "\($0) · \(row.detail)" } ?? row.detail
    }

    private var isChecking: Bool {
        model.checkingDeletion.contains(row.path)
    }

    private var isDimmed: Bool {
        row.isMissing || row.isDeleting
    }

    private var help: String {
        if row.isDeleting { return "Kelpie is deleting this worktree." }
        return row.isMissing ? "The folder of this worktree is missing." : "\(detail)\n\(row.path)"
    }
}

/// Outside the project tree a base row stands for its project, so it leads with the project name.
struct BaseRowView: View {
    let project: Project
    let branch: String
    let pullRequest: PullRequest?
    let jiraIssue: JiraRowIssue?
    let isBusy: Bool
    let model: WorkspaceModel

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                SearchHighlightedText(project.name)
                HStack(spacing: 6) {
                    if let jiraIssue {
                        JiraIssueBadge(jira: jiraIssue, space: .project(project.id), model: model)
                    }
                    SearchHighlightedText(branch)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if isBusy {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let pullRequest {
                        PullRequestBadge(pullRequest: pullRequest, space: .project(project.id), model: model)
                    }
                    if let homes = model.companionHomes[.project(project.id)] { CompanionMark(homes: homes) }
                }
            }
        } icon: {
            Image(systemName: "folder")
        }
        .padding(.vertical, 6)
        .help("\(branch)\n\(project.folder)")
    }
}

/// A group title with its count. It takes no clicks or keys, so it sits outside `SidebarItem`.
struct SidebarGroupHeader: View {
    let group: SpaceGroup
    let count: Int

    var body: some View {
        HStack {
            Text(group.title)
            Spacer()
            Text(count, format: .number)
                .monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The last row of a project in the tree, which folds its detached worktrees as a disclosure group does.
struct DetachedRowView: View {
    let count: Int
    let isExpanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text("Detached")
            } icon: {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isExpanded)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 4)
            if count > 0 {
                Text(count, format: .number)
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.secondary)
        .help("Worktrees with no branch checked out")
    }
}
