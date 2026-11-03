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
                SourceControlList(model: model, content: SourceControlContent(changes, problem: problem, now: context.date))
            }
        }
    }
}

private struct SourceControlList: View {
    let model: WorkspaceModel
    let content: SourceControlContent

    @State private var open: Set<String> = ["uncommitted", "commits"]
    @State private var openCommits: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                ForEach([content.banner, content.problem, content.note].compactMap(\.self), id: \.self) { line in
                    Label {
                        Text(verbatim: line)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                group(
                    "Uncommitted changes",
                    key: "uncommitted",
                    count: content.uncommitted.files.count + content.uncommitted.more,
                    group: content.uncommitted,
                    review: (.uncommitted, "Review Uncommitted Changes"),
                ) {
                    files(content.uncommitted)
                }
                if content.header.base != nil {
                    group("Commits", key: "commits", count: content.commits.count + content.moreCommits, group: nil) {
                        commits
                    }
                    group(
                        "Whole branch",
                        key: "branch",
                        count: content.branch.files.count + content.branch.more,
                        group: content.branch,
                        review: (.branch, "Review Branch"),
                    ) {
                        files(content.branch)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: content.header.branch)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            HStack(spacing: 6) {
                if let base = content.header.base {
                    Text(verbatim: "against \(base)")
                }
                Text(verbatim: content.header.files == 1 ? "1 file" : "\(content.header.files) files")
                Counts(additions: content.header.additions, deletions: content.header.deletions)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    private func group(
        _ title: String,
        key: String,
        count: Int,
        group: SourceControlContent.Group?,
        review: (scope: DiffScope, title: String)? = nil,
        @ViewBuilder rows: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                if open.contains(key) { open.remove(key) } else { open.insert(key) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: open.contains(key) ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .frame(width: 12)
                    Text(verbatim: title).font(.subheadline.weight(.semibold))
                    Text(verbatim: "\(count)").foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if let group { Counts(additions: group.additions, deletions: group.deletions) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                if let review {
                    Button(review.title) { model.openReview(review.scope) }
                }
            }
            if open.contains(key) {
                rows().padding(.leading, 18)
            }
        }
    }

    private func files(_ group: SourceControlContent.Group) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(group.files) { file in
                FileRow(file: file) { model.openDiff(file, preview: $0) } openFile: { model.openChangedFile(file) }
            }
            if group.more > 0 {
                Text(verbatim: "\(group.more) more").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var commits: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(content.commits) { commit in
                CommitRow(commit: commit, isOpen: openCommits.contains(commit.hash)) {
                    if openCommits.contains(commit.hash) { openCommits.remove(commit.hash) } else { openCommits.insert(commit.hash) }
                } review: {
                    model.openReview(.commit(commit.hash))
                }
                if openCommits.contains(commit.hash) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(commit.files) { file in
                            FileRow(file: file) { model.openDiff(file, preview: $0) } openFile: { model.openChangedFile(file) }
                        }
                    }
                    .padding(.leading, 18)
                }
            }
            if content.moreCommits > 0 {
                Text(verbatim: "\(content.moreCommits) more").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

/// A click shows the diff in the preview tab at once, and the second click of a double click keeps it.
/// A count-2 tap before a count-1 tap would hold every click for the double-click interval.
private struct FileRow: View {
    let file: SourceControlContent.File
    let open: (Bool) -> Void
    let openFile: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: file.letter)
                .font(.caption.monospaced().weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 12)
            Text(verbatim: file.name).lineLimit(1)
            Text(verbatim: file.folder)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer(minLength: 4)
            if let additions = file.change.additions, let deletions = file.change.deletions {
                Counts(additions: additions, deletions: deletions)
                Bar(bar: ChangeBar(additions: additions, deletions: deletions))
            } else {
                Text(verbatim: "binary").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .contentShape(.rect)
        .onTapGesture { open(true) }
        .simultaneousGesture(TapGesture(count: 2).onEnded { open(false) })
        .contextMenu {
            Button(CommandDescriptor.openDiff.title) { open(false) }
            Button(CommandDescriptor.openFile.title) { openFile() }
                .disabled(file.change.status == .deleted)
        }
        .help(file.change.previousPath.map { "\($0) to \(file.change.path)" } ?? file.change.path)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(true) }
    }

    private var tint: Color {
        switch file.change.status {
        case .added, .untracked: .green
        case .deleted: .red
        case .renamed: .purple
        case .conflicted: .orange
        case .modified: .blue
        }
    }
}

private struct CommitRow: View {
    let commit: SourceControlContent.Commit
    let isOpen: Bool
    let toggle: () -> Void
    let review: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 6) {
                Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .frame(width: 12)
                    .opacity(commit.isMerge ? 0 : 1)
                Text(verbatim: commit.shortHash)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                Text(verbatim: commit.subject)
                    .lineLimit(1)
                    .foregroundStyle(commit.isMerge ? .secondary : .primary)
                Spacer(minLength: 4)
                Text(verbatim: commit.age).foregroundStyle(.secondary)
                if !commit.isMerge {
                    Counts(additions: commit.additions, deletions: commit.deletions)
                }
            }
            .font(.callout)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(commit.isMerge)
        .contextMenu {
            if !commit.isMerge {
                Button("Review Commit", action: review)
            }
        }
        .help(commit.subject)
    }
}

private struct Counts: View {
    let additions: Int
    let deletions: Int

    var body: some View {
        HStack(spacing: 4) {
            Text(verbatim: "+\(additions)").foregroundStyle(.green)
            Text(verbatim: "−\(deletions)").foregroundStyle(.red)
        }
        .monospacedDigit()
    }
}

private struct Bar: View {
    let bar: ChangeBar

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0 ..< ChangeBar.blocks, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index < bar.green ? Color.green : index < bar.green + bar.red ? Color.red : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}
