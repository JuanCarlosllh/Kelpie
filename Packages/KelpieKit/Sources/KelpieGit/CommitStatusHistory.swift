import Foundation
import KelpieCore

/// The last run of a commit status whose final post is in: from the pending post before it, if any, to that post.
struct StatusRun: Equatable, Sendable {
    let start: Date?
    let end: Date
}

/// GraphQL keeps only a status's last post. The REST list keeps every post, newest first, 100 to a page.
enum CommitStatusHistory {
    static func arguments(repository: String, commit: String) -> [String] {
        ["api", "-X", "GET", "repos/\(repository)/commits/\(commit)/statuses", "-f", "per_page=100"]
    }

    static func runs(_ output: String) throws(PullRequestError) -> [String: StatusRun] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let posts: [Post]
        do {
            posts = try decoder.decode([Post].self, from: Data(output.utf8))
        } catch {
            throw .failed
        }
        return Dictionary(grouping: posts, by: \.context).compactMapValues { posts in
            let newest = posts.sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
            guard let last = newest.first, last.state != Post.pending else { return nil }
            let start = newest.dropFirst().prefix { $0.state == Post.pending }.last?.createdAt
            return StatusRun(start: start, end: last.createdAt)
        }
    }
}

private struct Post: Decodable {
    static let pending = "pending"

    let id: Int
    let context: String
    let state: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, context, state
        case createdAt = "created_at"
    }
}
