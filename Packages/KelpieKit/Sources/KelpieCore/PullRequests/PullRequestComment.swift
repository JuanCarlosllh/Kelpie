import Foundation

/// A post on the pull request's conversation, or the text of a submitted review.
public struct PullRequestComment: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case comment, approval, changeRequest, review
    }

    public let id: String
    /// "ghost" when the account is gone, as GitHub shows it.
    public let author: String
    public let isBot: Bool
    public let avatarURL: URL?
    /// Markdown as the author wrote it.
    public let body: String
    public let kind: Kind
    public let createdAt: Date
    public let url: URL?

    public init(
        id: String,
        author: String,
        isBot: Bool,
        avatarURL: URL?,
        body: String,
        kind: Kind,
        createdAt: Date,
        url: URL?,
    ) {
        self.id = id
        self.author = author
        self.isBot = isBot
        self.avatarURL = avatarURL
        self.body = body
        self.kind = kind
        self.createdAt = createdAt
        self.url = url
    }

    /// Service accounts such as svc-release-bot are users on GitHub, so the login counts too.
    public static func isBot(type: String?, login: String) -> Bool {
        let login = login.lowercased()
        return type == "Bot" || ["[bot]", "-bot", "_bot"].contains { login.hasSuffix($0) }
    }
}

public enum CommentAudience: String, CaseIterable, Codable, Sendable {
    case all, humans, bots

    public func includes(_ comment: PullRequestComment) -> Bool {
        switch self {
        case .all: true
        case .humans: !comment.isBot
        case .bots: comment.isBot
        }
    }
}
