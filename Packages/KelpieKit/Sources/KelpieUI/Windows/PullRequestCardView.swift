import KelpieCore
import SwiftUI

/// GitHub text goes through `Text(verbatim:)`, so a title is never read as markdown or a format string.
struct PullRequestCardView: View {
    let model: WorkspaceModel
    let space: Space
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if let pullRequest = model.pullRequest(of: space) {
            card(pullRequest, content: PullRequestCardContent(pullRequest))
                .onChange(of: pullRequest) { model.pullRequestCard.layout() }
        }
    }

    private func card(_ pullRequest: PullRequest, content: PullRequestCardContent) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pull Request")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                StatusGlyphView(glyph: pullRequest.status.glyph)
                    .frame(width: 14, height: 14)
                    .foregroundStyle(ink(pullRequest.status.tint))
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                VStack(alignment: .leading, spacing: 3) {
                    title(pullRequest)
                    Text(verbatim: content.reference)
                        .foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: pullRequest.status.label)
                    .foregroundStyle(ink(pullRequest.status.tint))
                ForEach([content.checks, content.review, content.threads].compactMap(\.self), id: \.text) { line in
                    Label {
                        Text(verbatim: line.text)
                    } icon: {
                        Image(systemName: line.symbol)
                    }
                    .foregroundStyle(ink(line.tint))
                }
                Text(verbatim: content.branch)
                    .foregroundStyle(.secondary)
                Text(verbatim: PullRequestCardContent.byline(pullRequest))
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.leading, 22)
        }
        .lineLimit(1)
        .padding(14)
        .frame(width: PullRequestCard.width, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .contain)
    }

    private func title(_ pullRequest: PullRequest) -> some View {
        Button {
            model.run(.openPullRequest, ["space": space.argument])
        } label: {
            Text(verbatim: pullRequest.title)
                .fontWeight(.medium)
                .underline()
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .help(pullRequest.openTitle)
    }

    private func ink(_ tint: StatusTint) -> Color {
        tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
    }
}
