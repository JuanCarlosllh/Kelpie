import KelpieCore
import SwiftUI

/// The Comments group of the Pull Request section. The audience stays as chosen while the user moves between spaces.
struct PullRequestComments: View {
    let activity: PullRequestActivity
    let base: URL?
    let open: ([String: String]) -> Void

    @State private var audience = CommentAudience.all

    var body: some View {
        let content = PullRequestCommentsContent(activity, audience: audience)
        VStack(alignment: .leading, spacing: 10) {
            Picker("Show comments from", selection: $audience) {
                ForEach(content.tabs, id: \.audience) { tab in
                    Text(verbatim: tab.title).tag(tab.audience)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if let empty = content.empty {
                Text(verbatim: empty).foregroundStyle(.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(content.cards) { card in
                    CommentCard(card: card, emoji: activity.emoji, base: base, open: open)
                }
            }
            if let more = content.more {
                Text(verbatim: more).foregroundStyle(.secondary)
            }
        }
    }
}

private struct CommentCard: View {
    let card: PullRequestCommentsContent.Card
    let emoji: [String: String]
    let base: URL?
    let open: ([String: String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(10)
            Divider()
            CommentBody(markdown: card.body, emoji: emoji, base: base)
                .equatable()
                .font(.body)
                .padding(10)
                .environment(\.openURL, OpenURLAction { url in
                    open(["comment": card.id, "link": url.absoluteString])
                    return .handled
                })
        }
        .background(.background.secondary, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            AsyncImage(url: card.avatarURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.tertiary)
            }
            .frame(width: 22, height: 22)
            .clipShape(.circle)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: card.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(verbatim: PullRequestCommentsContent.age(of: card.createdAt, now: context.date))
                    }
                    if card.isBot {
                        Text(verbatim: "BOT")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.tertiary))
                    }
                    if let label = card.label { Text(verbatim: label) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button {
                open(["comment": card.id])
            } label: {
                Image(systemName: "arrow.up.right.square")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Open on GitHub")
            .accessibilityLabel("Open on GitHub")
        }
    }
}
