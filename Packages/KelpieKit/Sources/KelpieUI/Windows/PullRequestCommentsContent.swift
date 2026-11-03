import Foundation
import KelpieCore

/// The text of the Comments group, built once so the view and the tests read the same words.
struct PullRequestCommentsContent: Equatable {
    struct Card: Equatable, Identifiable {
        let id: String
        let author: String
        let avatarURL: URL?
        let detail: String?
        let createdAt: Date
        let body: String
    }

    struct Tab: Equatable {
        let audience: CommentAudience
        let title: String
    }

    let tabs: [Tab]
    let cards: [Card]
    let empty: String?
    let more: String?

    init(_ activity: PullRequestActivity, audience: CommentAudience) {
        let comments = activity.orderedComments
        tabs = CommentAudience.allCases.map { audience in
            Tab(audience: audience, title: "\(audience.title) \(comments.filter(audience.includes).count)")
        }
        cards = comments.filter(audience.includes).map(Self.card)
        empty = cards.isEmpty ? audience.empty : nil
        more = activity.hasMoreComments ? "Older comments on GitHub" : nil
    }

    /// GitHub's short style, with plain digits. After a month the date reads better than a count of days.
    static func age(of date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(seconds / 60)m ago"
        case ..<86400: return "\(seconds / 3600)h ago"
        case ..<(30 * 86400): return "\(seconds / 86400)d ago"
        default: break
        }
        let calendar = Calendar.current
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US"))
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) { style = style.year() }
        return date.formatted(style)
    }

    private static let avatarHost = "avatars.githubusercontent.com"

    private static func card(_ comment: PullRequestComment) -> Card {
        let avatar = comment.avatarURL.flatMap { $0.scheme == "https" && $0.host() == avatarHost ? $0 : nil }
        return Card(
            id: comment.id,
            author: comment.author,
            avatarURL: avatar,
            detail: [comment.isBot ? "Bot" : nil, comment.kind.label].compactMap(\.self).joined(separator: " · ").nilIfEmpty,
            createdAt: comment.createdAt,
            body: comment.body,
        )
    }
}

private extension CommentAudience {
    var title: String {
        switch self {
        case .all: "All"
        case .humans: "Humans"
        case .bots: "Bots"
        }
    }

    var empty: String {
        switch self {
        case .all: "No comments"
        case .humans: "No comments from people"
        case .bots: "No comments from bots"
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

private extension PullRequestComment.Kind {
    var label: String? {
        switch self {
        case .comment: nil
        case .approval: "Approved"
        case .changeRequest: "Changes requested"
        case .review: "Reviewed"
        }
    }
}
