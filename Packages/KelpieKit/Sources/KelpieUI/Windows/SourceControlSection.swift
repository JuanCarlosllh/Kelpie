import KelpieCore
import SwiftUI

/// The inspector's Source Control section. Paths and commit subjects go through `Text(verbatim:)`, so they are never read as markdown.
struct SourceControlSection: View {
    let model: WorkspaceModel

    var body: some View {
        switch model.sourceControlPanel {
        case .absent(.looking):
            ContentUnavailableView {
                ProgressView().controlSize(.small)
            } description: {
                Text(verbatim: SourceControlAbsence.looking.message)
            }
        case let .absent(absence):
            ContentUnavailableView {
                Label(InspectorSection.sourceControl.title, systemImage: InspectorSection.sourceControl.symbol)
            } description: {
                Text(verbatim: absence.message)
            }
        case let .shown(changes, problem):
            TimelineView(.periodic(from: .now, by: 60)) { context in
                SourceControlBody(model: model, content: SourceControlContent(changes, problem: problem, now: context.date))
            }
        }
    }
}

private struct SourceControlBody: View {
    let model: WorkspaceModel
    let content: SourceControlContent

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if content.isEmpty {
                ContentUnavailableView {
                    Label("No Changes", systemImage: "checkmark.circle")
                } description: {
                    Text(verbatim: content.header.base.map { "\(content.header.branch) has no changes against \($0)." } ?? "There are no uncommitted changes.")
                }
                .frame(maxHeight: .infinity)
            } else {
                SourceControlOutline(model: model, content: content, space: model.selected)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: content.header.branch)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            HStack(spacing: 6) {
                Text(verbatim: content.header.summary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                CountsText(counts: content.header.counts)
                    .fixedSize()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            ForEach([content.banner, content.problem, content.note].compactMap(\.self), id: \.self) { line in
                Label {
                    Text(verbatim: line)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CountsText: View {
    let counts: SourceControlContent.Counts

    var body: some View {
        HStack(spacing: 4) {
            if let added = counts.added { Text(verbatim: added).foregroundStyle(.green) }
            if let removed = counts.removed { Text(verbatim: removed).foregroundStyle(.red) }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}
