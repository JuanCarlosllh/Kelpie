import KelpieCore
import SwiftUI

/// The inspector's Pull Request section. GitHub text goes through `Text(verbatim:)`, so it is never read as markdown.
struct PullRequestSection: View {
    let model: WorkspaceModel

    var body: some View {
        switch model.pullRequestPanel {
        case .absent(.looking):
            ContentUnavailableView {
                ProgressView().controlSize(.small)
            } description: {
                Text(verbatim: PullRequestAbsence.looking.message)
            }
        case let .absent(absence):
            ContentUnavailableView {
                Label(InspectorSection.pullRequest.title, systemImage: InspectorSection.pullRequest.symbol)
            } description: {
                Text(verbatim: absence.message)
            }
        case let .shown(pullRequest, activity, problem):
            PullRequestDetailView(model: model, pullRequest: pullRequest, activity: activity, problem: problem)
        }
    }
}

private struct PullRequestDetailView: View {
    let model: WorkspaceModel
    let pullRequest: PullRequest
    let activity: PullRequestActivity?
    let problem: PullRequestError?
    @State private var showsFolded = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if let problem {
                    Label {
                        Text(verbatim: "Not current: \(problem.description)")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                if let activity {
                    groups(PullRequestSectionContent(activity), activity: activity)
                } else if problem == nil {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: pullRequest.id) { showsFolded = false }
    }

    private var header: some View {
        let content = PullRequestCardContent(pullRequest)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            StatusGlyphView(glyph: pullRequest.status.glyph)
                .frame(width: 14, height: 14)
                .foregroundStyle(ink(pullRequest.status.tint))
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
            VStack(alignment: .leading, spacing: 3) {
                Button {
                    open()
                } label: {
                    Text(verbatim: pullRequest.title)
                        .fontWeight(.medium)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .help(pullRequest.openTitle)
                Group {
                    Text(verbatim: content.reference)
                    Text(verbatim: pullRequest.status.label).foregroundStyle(ink(pullRequest.status.tint))
                    Text(verbatim: content.branch)
                    Text(verbatim: PullRequestCardContent.byline(pullRequest))
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func groups(_ content: PullRequestSectionContent, activity: PullRequestActivity) -> some View {
        if !activity.checks.isEmpty || content.moreChecks != nil {
            group("Checks", count: activity.checks.count + activity.moreChecks) {
                ForEach(content.checks) { row in link(row, item: "check") }
                if let summary = content.foldedSummary {
                    DisclosureGroup(isExpanded: $showsFolded) {
                        ForEach(content.folded) { row in link(row, item: "check") }
                    } label: {
                        Text(verbatim: summary).foregroundStyle(.secondary)
                    }
                }
                if let more = content.moreChecks { Text(verbatim: more).foregroundStyle(.secondary) }
            }
        }
        if !content.reviews.isEmpty {
            group("Reviews", count: nil) {
                ForEach(content.reviews) { row in line(row) }
            }
        }
        if !content.threads.isEmpty {
            group("Unresolved", count: content.threads.count) {
                ForEach(content.threads) { row in link(row, item: "thread") }
                if let more = content.moreThreads { Text(verbatim: more).foregroundStyle(.secondary) }
            }
        }
    }

    private func group(_ title: String, count: Int?, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).textCase(.uppercase)
                Spacer()
                if let count { Text(verbatim: String(count)).font(.caption).monospacedDigit() }
            }
            .foregroundStyle(.secondary)
            rows().font(.subheadline)
        }
    }

    private func link(_ row: PullRequestSectionContent.Row, item: String) -> some View {
        Button {
            open([item: row.id])
        } label: {
            line(row).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(row.help ?? row.text)
    }

    private func line(_ row: PullRequestSectionContent.Row) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: row.text).lineLimit(1)
                if let detail = row.detail {
                    Text(verbatim: detail).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        } icon: {
            Image(systemName: row.symbol).foregroundStyle(ink(row.tint))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func open(_ item: [String: String] = [:]) {
        model.run(.openPullRequest, item.merging(["space": model.selected.argument]) { current, _ in current })
    }

    private func ink(_ tint: StatusTint) -> Color {
        tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
    }
}
