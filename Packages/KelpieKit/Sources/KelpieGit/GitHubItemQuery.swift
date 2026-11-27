import Foundation
import KelpieCore

/// Arguments for `gh api graphql` that read many pull requests and issues in one call, one alias each.
/// Owners and names ride as `-f` variables. A number is an integer, so it goes into the query as written.
enum GitHubItemQuery {
    private static let fields = "__typename ... on PullRequest { title state isDraft updatedAt author { login } "
        + "commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } } "
        + "... on Issue { title state updatedAt author { login } }"

    static func arguments(_ numbers: [GitHubNumber]) -> [String] {
        let declarations = numbers.indices.flatMap { ["$o\($0): String!", "$n\($0): String!"] }.joined(separator: ", ")
        let aliases = numbers.enumerated().map { index, number in
            "r\(index): repository(owner: $o\(index), name: $n\(index)) { issueOrPullRequest(number: \(number.number)) { \(fields) } }"
        }
        let document = "query(\(declarations)) { \(aliases.joined(separator: " ")) }"
        return ["api", "graphql", "-f", "query=\(document)"] + numbers.enumerated().flatMap { index, number in
            ["-f", "o\(index)=\(number.owner)", "-f", "n\(index)=\(number.repository)"]
        }
    }
}

/// An alias GitHub could not resolve is null beside the others, with its error in the reply's `errors`.
enum GitHubItemResponse {
    static func decode(_ output: String, numbers: [GitHubNumber]) throws(PullRequestError) -> [GitHubNumber: GitHubItem] {
        let envelope: Envelope<[String: ItemRepository?]> = try PullRequestResponse.parse(output)
        guard let data = envelope.data else { throw .failed }
        var items: [GitHubNumber: GitHubItem] = [:]
        for (index, number) in numbers.enumerated() {
            if let node = data["r\(index)"]??.issueOrPullRequest { items[number] = node.item }
        }
        return items
    }
}

private struct ItemRepository: Decodable {
    let issueOrPullRequest: ItemNode?
}

private struct ItemNode: Decodable {
    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case title, state, isDraft, updatedAt, author, commits
    }

    let typename: String
    let title: String
    let state: String
    let isDraft: Bool?
    let updatedAt: Date?
    let author: ItemAuthor?
    let commits: Nodes<ItemCommitNode>?

    var item: GitHubItem {
        let isPullRequest = typename == "PullRequest"
        let state: GitHubItem.State = switch state {
        case "MERGED": .merged
        case "CLOSED": .closed
        default: isDraft == true ? .draft : .open
        }
        let rollup = commits?.nodes.last?.commit.statusCheckRollup?.state
        return GitHubItem(
            kind: isPullRequest ? .pullRequest : .issue, title: title, state: state, author: author?.login, updated: updatedAt,
            checks: rollup.map(CheckOutcome.init(github:)),
        )
    }
}

private struct ItemAuthor: Decodable {
    let login: String
}

private struct ItemCommitNode: Decodable {
    let commit: ItemCommit
}

private struct ItemCommit: Decodable {
    let statusCheckRollup: ItemRollup?
}

private struct ItemRollup: Decodable {
    let state: String
}
