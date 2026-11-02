import Foundation
import KelpieCore

struct CommentAuthor: Decodable {
    let typename: String
    let login: String
    let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case login, avatarUrl
    }
}

/// A post on the pull request's conversation. GitHub hides a minimized one behind a fold, so it is left out.
struct CommentNode: Decodable {
    let id: String
    let author: CommentAuthor?
    let body: String
    let createdAt: Date
    let url: String
    let isMinimized: Bool

    var comment: PullRequestComment? {
        guard !isMinimized else { return nil }
        return PullRequestComment(id: id, author: author, body: body, kind: .comment, at: createdAt, url: url)
    }
}

/// The text of a review. Reviews that only hold inline comments have an empty body, and a pending one is unsent.
struct ReviewTextNode: Decodable {
    let id: String
    let author: CommentAuthor?
    let body: String
    let state: String
    let submittedAt: Date?
    let url: String
    let isMinimized: Bool

    var comment: PullRequestComment? {
        guard !isMinimized, state != "PENDING", let submittedAt,
              !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return PullRequestComment(id: id, author: author, body: body, kind: kind, at: submittedAt, url: url)
    }

    private var kind: PullRequestComment.Kind {
        switch state {
        case "APPROVED": .approval
        case "CHANGES_REQUESTED": .changeRequest
        default: .review
        }
    }
}

private extension PullRequestComment {
    /// GitHub shows a deleted account as ghost.
    init(id: String, author: CommentAuthor?, body: String, kind: Kind, at date: Date, url: String) {
        let login = author?.login ?? "ghost"
        self.init(
            id: id,
            author: login,
            isBot: Self.isBot(type: author?.typename, login: login),
            avatarURL: author?.avatarUrl.flatMap(URL.init(string:)),
            body: body,
            kind: kind,
            createdAt: date,
            url: URL(string: url),
        )
    }
}
