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
    /// Kept across pull requests, as a group the user closed is one they do not want to read.
    @State private var closedGroups: Set<DetailGroup> = []
    @State private var audience = CommentAudience.all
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
            .hoverUnderline()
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
            group(.checks, activity: activity) {
                if let overview = content.overview { summary(overview, folds: !content.folded.isEmpty) }
                ForEach(content.checks) { entry in check(entry) }
                if showsFolded {
                    ForEach(content.folded) { entry in check(entry) }
                }
                if let more = content.moreChecks { Text(verbatim: more).foregroundStyle(.secondary) }
            }
        }
        if !content.reviews.isEmpty {
            group(.reviews, activity: activity) {
                ForEach(content.reviews) { row in line(row) }
            }
        }
        if !content.threads.isEmpty {
            group(.unresolved, activity: activity) {
                ForEach(content.threads) { row in link(row, item: "thread") }
                if let more = content.moreThreads { Text(verbatim: more).foregroundStyle(.secondary) }
            }
        }
        if !activity.comments.isEmpty || activity.hasMoreComments {
            let comments = PullRequestCommentsContent(activity, audience: audience)
            group(.comments, activity: activity) {
                PullRequestComments(content: comments, emoji: activity.emoji, base: pullRequest.webURL) { open($0) }
            }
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
            .hoverHighlight(spread: 4)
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
            .hoverHighlight(spread: 4)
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
        .hoverHighlight(spread: 4)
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

private enum DetailGroup: String, CaseIterable {
    case checks = "Checks"
    case reviews = "Reviews"
    case unresolved = "Unresolved"
    case comments = "Comments"
}

extension PullRequestDetailView {
    private func group(_ kind: DetailGroup, activity: PullRequestActivity, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            groupHeader(kind, activity: activity) {
                withAnimation(.snappy) { closedGroups.formSymmetricDifference([kind]) }
            }
            if !closedGroups.contains(kind) { rows().font(.subheadline) }
        }
    }

    private func groupHeader(_ kind: DetailGroup, activity: PullRequestActivity, toggle: @escaping () -> Void) -> some View {
        let isOpen = !closedGroups.contains(kind)
        let title = kind.rawValue
        let count: Int? = switch kind {
        case .unresolved: activity.threads.count
        case .comments: activity.comments.count
        case .checks, .reviews: nil
        }
        return VStack(alignment: .leading, spacing: 10) {
            Button(action: toggle) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                    Text(verbatim: title).font(.subheadline.weight(.semibold))
                    Spacer()
                    if let count { Text(verbatim: String(count)).font(.caption).monospacedDigit() }
                }
                .foregroundStyle(.secondary)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight(spread: 4)
            .help(isOpen ? "Hide \(title.lowercased())" : "Show \(title.lowercased())")
            .accessibilityLabel(title)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen, kind == .comments {
                Picker("Show comments from", selection: $audience) {
                    ForEach(PullRequestCommentsContent(activity, audience: audience).tabs, id: \.audience) { tab in
                        Text(verbatim: tab.title).tag(tab.audience)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .clickable()
            }
        }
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
