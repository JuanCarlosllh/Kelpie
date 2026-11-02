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
    /// The summary's icon sets it, so every row's text starts at the same edge.
    private static let iconColumn = 22.0
    private static let groupIndent = 14.0

    @State private var showsFolded = false
    @State private var openGroups: Set<String> = []
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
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
        .onChange(of: pullRequest.id) {
            showsFolded = false
            openGroups = []
        }
    }

    private var header: some View {
        let content = PullRequestCardContent(pullRequest)
        let tint = ink(pullRequest.status.tint)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                StatusGlyphView(glyph: pullRequest.status.glyph).frame(width: 12, height: 12)
                Text(verbatim: pullRequest.status.label)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: .capsule)
            Button {
                open()
            } label: {
                Text(verbatim: pullRequest.title)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .help(pullRequest.openTitle)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: content.reference)
                Text(verbatim: content.branch)
                Text(verbatim: PullRequestCardContent.byline(pullRequest))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func groups(_ content: PullRequestSectionContent, activity: PullRequestActivity) -> some View {
        if !activity.checks.isEmpty || content.moreChecks != nil {
            group("Checks", count: nil) {
                if let overview = content.overview { summary(overview, folds: !content.folded.isEmpty) }
                ForEach(content.checks) { entry in check(entry) }
                if showsFolded {
                    ForEach(content.folded) { entry in check(entry) }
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
        if !activity.comments.isEmpty || activity.hasMoreComments {
            group("Comments", count: activity.comments.count) {
                PullRequestComments(activity: activity, base: pullRequest.webURL) { open($0) }
            }
        }
    }

    private func group(_ title: String, count: Int?, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).textCase(.uppercase)
                Spacer()
                if let count { Text(verbatim: String(count)).font(.caption).monospacedDigit() }
            }
            .foregroundStyle(.secondary)
            rows().font(.subheadline)
        }
    }

    /// Folds the passed and skipped rows, so the ones that need attention stay in view.
    @ViewBuilder
    private func summary(_ overview: PullRequestSectionContent.Overview, folds: Bool) -> some View {
        let label = VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: overview.symbol)
                    .font(.title2)
                    .foregroundStyle(ink(overview.tint))
                    .frame(width: Self.iconColumn)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: overview.text).font(.body.weight(.semibold)).monospacedDigit()
                    if let detail = overview.detail {
                        Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if let elapsed = overview.elapsed { ElapsedText(elapsed: elapsed) }
                if folds {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(showsFolded ? 90 : 0))
                }
            }
            CheckBar(segments: overview.segments.map { (ink($0.tint), $0.count) })
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        if folds {
            Button {
                withAnimation(.snappy) { showsFolded.toggle() }
            } label: {
                label
            }
            .buttonStyle(.plain)
            .help(showsFolded ? "Hide passed and skipped checks" : "Show passed and skipped checks")
        } else {
            label
        }
    }

    @ViewBuilder
    private func check(_ entry: PullRequestSectionContent.Entry) -> some View {
        if entry.members.isEmpty {
            link(entry.row, item: "check")
        } else {
            let isOpen = openGroups.contains(entry.id)
            Button {
                withAnimation(.snappy) { openGroups.formSymmetricDifference([entry.id]) }
            } label: {
                line(entry.row, count: entry.count, isOpen: isOpen).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(isOpen ? "Hide the \(entry.row.text) checks" : "Show the \(entry.row.text) checks")
            if isOpen {
                ForEach(entry.members) { row in link(row, item: "check").padding(.leading, Self.groupIndent) }
            }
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

    private func line(_ row: PullRequestSectionContent.Row, count: String? = nil, isOpen: Bool? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: row.symbol).foregroundStyle(ink(row.tint)).frame(width: Self.iconColumn)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: row.text).lineLimit(1)
                    if let count { Text(verbatim: count).foregroundStyle(.secondary).monospacedDigit() }
                }
                if let detail = row.detail {
                    Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            if let elapsed = row.elapsed { ElapsedText(elapsed: elapsed) }
            if let isOpen {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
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

private struct ElapsedText: View {
    let elapsed: PullRequestSectionContent.Elapsed

    var body: some View {
        Group {
            switch elapsed {
            case let .took(text):
                Text(verbatim: text)
            case let .since(start):
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(verbatim: PullRequestSectionContent.took(context.date.timeIntervalSince(start)) ?? "0s")
                }
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }
}

/// One segment per outcome, as wide as its share of the checks.
private struct CheckBar: View {
    let segments: [(color: Color, count: Int)]

    var body: some View {
        GeometryReader { proxy in
            let total = max(1, segments.reduce(0) { $0 + $1.count })
            let width = proxy.size.width - CGFloat(segments.count - 1) * 2
            HStack(spacing: 2) {
                ForEach(segments.indices, id: \.self) { index in
                    Capsule()
                        .fill(segments[index].color)
                        .frame(width: max(3, width * CGFloat(segments[index].count) / CGFloat(total)))
                }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}
