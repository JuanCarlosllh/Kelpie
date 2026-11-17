import KelpieCore
import SwiftUI

/// The inspector's Issue section. Tracker text goes through `Text(verbatim:)`, so it is never read as markdown.
struct IssueSection: View {
    let model: WorkspaceModel

    var body: some View {
        switch model.issuePanel {
        case .absent(.looking):
            ContentUnavailableView {
                ProgressView().controlSize(.small)
            } description: {
                Text(verbatim: IssueAbsence.looking.message)
            }
        case let .absent(absence):
            ContentUnavailableView {
                Label(InspectorSection.issue.title, systemImage: InspectorSection.issue.symbol)
            } description: {
                Text(verbatim: absence.message)
            } actions: {
                if case let .notConfigured(_, settings) = absence {
                    Button("Open Settings…") { model.run(.openSettings, ["section": settings]) }
                }
            }
        case let .shown(tracker, summary, details, problem):
            IssueDetailView(model: model, tracker: tracker, summary: summary, details: details, problem: problem)
        }
    }
}

private enum IssueGroup: String {
    case parent = "Parent"
    case description = "Description"
    case subtasks = "Subtasks"
    case links = "Linked Issues"
    case comments = "Comments"
}

private struct IssueDetailView: View {
    let model: WorkspaceModel
    let tracker: String
    let summary: IssueSummary
    let details: IssueDetails?
    let problem: IssueError?
    private static let iconColumn = 18.0

    /// Kept across issues, as a group the user closed is one they do not want to read.
    @State private var closedGroups: Set<IssueGroup> = []
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var service: String { model.issueTrackerName(tracker) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(details?.summary ?? summary)
                if let problem {
                    Label {
                        Text(verbatim: "Not current: \(problem.description)")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                if let details {
                    groups(details, content: IssueSectionContent(details, service: service))
                } else if problem == nil {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func header(_ issue: IssueSummary) -> some View {
        let tint = ink(IssueSectionContent.tint(of: issue.status.category))
        return VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(verbatim: issue.status.name)
            } icon: {
                Image(systemName: IssueSectionContent.symbol(of: issue.status.category))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: .capsule)
            Button {
                open()
            } label: {
                Text(verbatim: issue.title).font(.headline).multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .hoverUnderline()
            .help("Open \(issue.key) in \(service)")
            HStack(spacing: 5) {
                if let icon = model.issueIcon(tracker: tracker, at: issue.typeIcon) {
                    Image(nsImage: icon).resizable().frame(width: 14, height: 14).accessibilityHidden(true)
                }
                Text(verbatim: [issue.typeName, issue.key].compactMap(\.self).joined(separator: " · ")).textSelection(.enabled)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func groups(_ details: IssueDetails, content: IssueSectionContent) -> some View {
        facts(content.facts)
        if let parent = details.parent {
            group(.parent) { issueRow(parent) }
        }
        group(.description) {
            if let description = content.description {
                CommentBody(markdown: description, emoji: [:], base: summary.url)
                    .equatable()
                    .font(.callout)
                    .environment(\.openURL, OpenURLAction { url in
                        open(["link": url.absoluteString])
                        return .handled
                    })
            } else {
                Text(verbatim: "No description").foregroundStyle(.tertiary)
            }
        }
        if !details.subtasks.isEmpty {
            group(.subtasks, count: content.subtaskProgress) {
                ForEach(details.subtasks) { issueRow($0) }
            }
        }
        if !details.links.isEmpty {
            group(.links, count: String(details.links.count)) {
                ForEach(details.links.indices, id: \.self) { index in
                    issueRow(details.links[index].issue, relation: details.links[index].relation)
                }
            }
        }
        group(.comments, count: String(details.commentCount)) {
            comments(content)
        }
    }

    /// Labels sit right-aligned against their values, as in Finder's Get Info and Xcode's inspectors.
    private func facts(_ facts: [IssueSectionContent.Fact]) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 6) {
            ForEach(facts) { fact in
                GridRow {
                    Text(verbatim: fact.label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    value(fact.value)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private func value(_ value: IssueSectionContent.Value) -> some View {
        switch value {
        case let .text(text):
            Text(verbatim: text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        case let .none(text):
            Text(verbatim: text).foregroundStyle(.tertiary)
        case let .person(person):
            HStack(spacing: 5) {
                Avatar(url: person.avatarURL, size: 16)
                Text(verbatim: person.name).lineLimit(1)
            }
        }
    }

    private func issueRow(_ issue: IssueSummary, relation: String? = nil) -> some View {
        Button {
            open(["issue": issue.key])
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: IssueSectionContent.symbol(of: issue.status.category))
                    .foregroundStyle(ink(IssueSectionContent.tint(of: issue.status.category)))
                    .frame(width: Self.iconColumn)
                    .accessibilityLabel(issue.status.name)
                VStack(alignment: .leading, spacing: 1) {
                    if let relation { Text(verbatim: relation.capitalizedSentence).font(.caption).foregroundStyle(.secondary) }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: issue.key).foregroundStyle(.secondary).monospacedDigit()
                        Text(verbatim: issue.title).lineLimit(1).truncationMode(.tail)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(spread: 4)
        .linkPointer()
        .help("\(issue.title) — \(issue.status.name)")
        .contextMenu { Button("Open in \(service)") { open(["issue": issue.key]) } }
    }

    @ViewBuilder
    private func comments(_ content: IssueSectionContent) -> some View {
        if content.comments.isEmpty, content.moreComments == nil {
            Text(verbatim: "No comments").foregroundStyle(.tertiary)
        }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(content.comments) { card in
                CommentRow(card: card, emoji: [:], base: summary.url, service: service, open: open)
                if card.id != content.comments.last?.id { Divider() }
            }
        }
        if let more = content.moreComments {
            Button(more) { open() }.buttonStyle(.link).padding(.top, 8)
        }
    }

    private func group(_ kind: IssueGroup, count: String? = nil, @ViewBuilder rows: () -> some View) -> some View {
        let isOpen = !closedGroups.contains(kind)
        return VStack(alignment: .leading, spacing: 10) {
            InspectorGroupHeader(title: kind.rawValue, count: count, isOpen: isOpen) {
                withAnimation(.snappy) { closedGroups.formSymmetricDifference([kind]) }
            }
            if isOpen { rows().font(.subheadline) }
        }
    }

    private func open(_ item: [String: String] = [:]) {
        model.run(.openIssue, item.merging(["space": model.selected.argument]) { current, _ in current })
    }

    private func ink(_ tint: StatusTint) -> Color {
        tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
    }
}

private struct Avatar: View {
    let url: URL?
    let size: Double

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.tertiary)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

private extension String {
    /// Jira names relations in lowercase, such as "is blocked by".
    var capitalizedSentence: String {
        prefix(1).uppercased() + dropFirst()
    }
}
