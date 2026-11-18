import KelpieCore
import SwiftUI

/// The rows of the Comments group, laid out as Mail lays out a conversation.
struct PullRequestComments: View {
    let content: PullRequestCommentsContent
    let emoji: [String: String]
    let base: URL?
    let open: ([String: String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = content.empty {
                Text(verbatim: empty).foregroundStyle(.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(content.cards) { card in
                    CommentRow(card: card, emoji: emoji, base: base, service: "GitHub", open: open)
                    if card.id != content.cards.last?.id { Divider() }
                }
            }
            if let more = content.more {
                Text(verbatim: more).foregroundStyle(.secondary).padding(.top, 8)
            }
        }
    }
}

/// A comment laid out as Mail lays out a message; `service` names where "Open on" goes.
struct CommentRow: View {
    let card: CommentCard
    let emoji: [String: String]
    let base: URL?
    let service: String
    let open: ([String: String]) -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            CommentBody(markdown: card.body, emoji: emoji, base: base)
                .equatable()
                .font(.callout)
                .environment(\.openURL, OpenURLAction { url in
                    open(["comment": card.id, "link": url.absoluteString])
                    return .handled
                })
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Open on \(service)") { open(["comment": card.id]) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open on \(service)") { open(["comment": card.id]) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            AsyncImage(url: card.avatarURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.tertiary)
            }
            .frame(width: 24, height: 24)
            .clipShape(.circle)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: card.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(verbatim: PullRequestCommentsContent.age(of: card.createdAt, now: context.date))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if let detail = card.detail {
                    Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Button {
                open(["comment": card.id])
            } label: {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .hoverHighlight()
            .linkPointer()
            .opacity(isHovered ? 1 : 0)
            .help("Open on \(service)")
            .accessibilityHidden(true)
        }
    }
}
