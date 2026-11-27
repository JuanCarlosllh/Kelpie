import Foundation
import KelpieCore

enum PullRequestResponse {
    /// A branch asked by name keeps the answer of its own field, and a search finds only heads that start with its prefix.
    static func decode(_ output: String, branches: [String], headPrefixes: [String] = []) throws(PullRequestError) -> [String: PullRequest] {
        let envelope: Envelope<QueryData> = try parse(output)
        guard let data = envelope.data, let repository = data.repository else { throw .failed }
        var found: [String: PullRequest] = [:]
        for (index, prefix) in headPrefixes.enumerated() {
            let hits = (data.searches["s\(index)"]?.nodes ?? []).compactMap(\.found).filter { $0.head.hasPrefix(prefix) }
            for (head, members) in Dictionary(grouping: hits, by: \.head) {
                found[head] = PullRequest.current(of: members.map(\.pullRequest))
            }
        }
        for (index, branch) in branches.enumerated() {
            let candidates = repository["b\(index)"]?.nodes.compactMap(\.pullRequest) ?? []
            found[branch] = PullRequest.current(of: candidates)
        }
        return found
    }

    static func threads(_ output: String) throws(PullRequestError) -> [String: ReviewThreadTally] {
        let envelope: Envelope<NodesData> = try parse(output)
        guard let nodes = envelope.data?.nodes else { throw .failed }
        return nodes.compactMap(\.self).reduce(into: [:]) { tallies, node in
            let open = node.reviewThreads.nodes.filter { !$0.isResolved }
            let byBots = open.filter { $0.comments.nodes.first?.author?.isBot == true }
            tallies[node.id] = ReviewThreadTally(unresolved: open.count, unresolvedByBots: byBots.count)
        }
    }

    static func parse<Payload: Decodable>(_ output: String) throws(PullRequestError) -> Envelope<Payload> {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(Envelope<Payload>.self, from: Data(output.utf8))
        } catch {
            throw .failed
        }
    }
}

extension PullRequestError {
    init(status: Int32) {
        switch status {
        case 127: self = .ghMissing
        case 4: self = .notAuthenticated
        default: self = .failed
        }
    }
}

struct Envelope<Payload: Decodable>: Decodable {
    let data: Payload?
}

struct Nodes<Node: Decodable>: Decodable {
    let nodes: [Node]
}

private struct QueryData: Decodable {
    let repository: [String: Nodes<PullRequestNode>]?
    let searches: [String: Nodes<SearchHit>]

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: FieldKey.self)
        repository = try container.decodeIfPresent([String: Nodes<PullRequestNode>].self, forKey: FieldKey("repository"))
        searches = container.allKeys.filter { $0.stringValue != "repository" }.reduce(into: [:]) { searches, key in
            searches[key.stringValue] = try? container.decode(Nodes<SearchHit>.self, forKey: key)
        }
    }
}

private struct FieldKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(_ stringValue: String) {
        self.stringValue = stringValue
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue _: Int) {
        nil
    }
}

/// A search may answer a node of another type, which decodes as nothing instead of failing the whole reply.
private struct SearchHit: Decodable {
    let found: (head: String, pullRequest: PullRequest)?

    private enum CodingKeys: String, CodingKey {
        case headRefName
    }

    init(from decoder: any Decoder) throws {
        let head = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .headRefName)
        let pullRequest = (try? PullRequestNode(from: decoder))?.pullRequest
        found = if let head, let pullRequest { (head, pullRequest) } else { nil }
    }
}

/// Raw strings, so a value GitHub adds later takes a fallback that never reads as shipped or ready.
private struct PullRequestNode: Decodable {
    let id: String
    let number: Int
    let title: String
    let url: String
    let state: String
    let isDraft: Bool
    let updatedAt: Date
    let mergeable: String
    let mergeStateStatus: String
    let baseRefName: String
    let additions: Int
    let deletions: Int
    let reviewDecision: String?
    let author: Login?
    let repository: Repository
    let commits: Nodes<CommitNode>

    var pullRequest: PullRequest? {
        guard let url = URL(string: url) else { return nil }
        let rollup = commits.nodes.last?.commit.statusCheckRollup
        return PullRequest(
            id: id,
            number: number,
            title: title,
            url: url,
            state: PullRequestState(rawValue: state) ?? .open,
            isDraft: isDraft,
            updatedAt: updatedAt,
            mergeable: Mergeable(rawValue: mergeable) ?? .unknown,
            mergeState: MergeStateStatus(rawValue: mergeStateStatus) ?? .unknown,
            checks: rollup.map { CheckState(rawValue: $0.state) ?? .pending },
            details: PullRequestDetails(
                repository: repository.nameWithOwner,
                baseBranch: baseRefName,
                author: author?.login,
                reviewDecision: reviewDecision.map(ReviewDecision.init(github:)),
                additions: additions,
                deletions: deletions,
                checkCounts: rollup.map(\.contexts.counts),
            ),
        )
    }
}

private extension ReviewDecision {
    init(github: String) {
        switch github {
        case "APPROVED": self = .approved
        case "CHANGES_REQUESTED": self = .changesRequested
        default: self = .reviewRequired
        }
    }
}

private struct CommitNode: Decodable {
    let commit: Commit
}

private struct Commit: Decodable {
    let statusCheckRollup: Rollup?
}

private struct Rollup: Decodable {
    let state: String
    let contexts: Contexts
}

private struct Contexts: Decodable {
    let checkRunCountsByState: [StateCount]?
    let statusContextCountsByState: [StateCount]?

    var counts: CheckCounts {
        ((checkRunCountsByState ?? []) + (statusContextCountsByState ?? [])).reduce(into: CheckCounts()) { counts, entry in
            counts.add(CheckOutcome(github: entry.state), count: entry.count)
        }
    }
}

private struct StateCount: Decodable {
    let state: String
    let count: Int
}

private struct Repository: Decodable {
    let nameWithOwner: String
}

private struct NodesData: Decodable {
    let nodes: [ThreadsNode?]
}

private struct ThreadsNode: Decodable {
    let id: String
    let reviewThreads: Nodes<ReviewThread>
}

private struct ReviewThread: Decodable {
    let isResolved: Bool
    let comments: Nodes<ThreadComment>
}

private struct ThreadComment: Decodable {
    let author: ThreadAuthor?
}

struct Login: Decodable {
    let login: String
}

struct ThreadAuthor: Decodable {
    let typename: String?
    let login: String

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case login
    }

    var isBot: Bool {
        PullRequestComment.isBot(type: typename, login: login)
    }
}
