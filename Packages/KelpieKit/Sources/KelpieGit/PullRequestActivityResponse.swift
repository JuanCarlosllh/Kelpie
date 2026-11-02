import Foundation
import KelpieCore

enum PullRequestActivityResponse {
    /// A null node means GitHub no longer shows the pull request to this account.
    static func decode(_ output: String) throws(PullRequestError) -> PullRequestActivity {
        let envelope: Envelope<ActivityData> = try PullRequestResponse.parse(output)
        guard let node = envelope.data?.node else { throw .failed }
        return node.activity
    }
}

private struct ActivityData: Decodable {
    let node: ActivityNode?
}

private struct Counted<Node: Decodable>: Decodable {
    let totalCount: Int
    let nodes: [Node]
}

private struct ActivityNode: Decodable {
    let id: String
    let commits: Nodes<CommitNode>
    let latestOpinionatedReviews: Nodes<ReviewNode>
    let reviewRequests: Nodes<RequestNode>
    let reviewThreads: Counted<ThreadNode>

    var activity: PullRequestActivity {
        let contexts = commits.nodes.last?.commit.statusCheckRollup?.contexts
        let checks = contexts?.nodes.compactMap(\.check) ?? []
        let requested = reviewRequests.nodes.compactMap { $0.requestedReviewer?.name }
        return PullRequestActivity(
            id: id,
            checks: checks,
            moreChecks: max(0, (contexts?.totalCount ?? 0) - checks.count),
            reviews: latestOpinionatedReviews.nodes.compactMap(\.review).filter { !requested.contains($0.login) },
            requested: requested,
            threads: reviewThreads.nodes.filter { !$0.isResolved }.map(\.thread),
            hasMoreThreads: reviewThreads.totalCount > reviewThreads.nodes.count,
        )
    }
}

private struct CommitNode: Decodable {
    let commit: Commit
}

private struct Commit: Decodable {
    let statusCheckRollup: Rollup?
}

private struct Rollup: Decodable {
    let contexts: Counted<ContextNode>
}

/// `CheckRun` and `StatusContext` name the same idea differently. A kind GitHub adds later drops out of the list.
private struct ContextNode: Decodable {
    let typename: String
    let id: String?
    let name: String?
    let status: String?
    let conclusion: String?
    let isRequired: Bool?
    let detailsUrl: String?
    let url: String?
    let startedAt: Date?
    let completedAt: Date?
    let title: String?
    let checkSuite: CheckSuite?
    let context: String?
    let state: String?
    let targetUrl: String?
    let description: String?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case id, name, status, conclusion, isRequired, detailsUrl, url, startedAt, completedAt, title, checkSuite
        case context, state, targetUrl, description, createdAt
    }

    var check: PullRequestCheck? {
        switch typename {
        case "CheckRun":
            guard let id, let name, let status else { return nil }
            return PullRequestCheck(
                id: id,
                name: name,
                outcome: CheckOutcome(status: status, conclusion: conclusion),
                isRequired: isRequired ?? false,
                detailsURL: detailsUrl.flatMap(URL.init(string:)),
                pageURL: url.flatMap(URL.init(string:)),
                source: checkSuite?.workflowRun?.workflow.name ?? checkSuite?.app?.name,
                summary: title.flatMap(Self.text),
                startedAt: startedAt,
                completedAt: completedAt,
            )
        case "StatusContext":
            guard let id, let context, let state else { return nil }
            // A status keeps only the time of its last state: the start while it runs, the end once done.
            let outcome = CheckOutcome(github: state)
            return PullRequestCheck(
                id: id,
                name: context,
                outcome: outcome,
                isRequired: isRequired ?? false,
                detailsURL: targetUrl.flatMap(URL.init(string:)),
                pageURL: nil,
                summary: description.flatMap(Self.text),
                startedAt: outcome == .running ? createdAt : nil,
                completedAt: outcome == .running ? nil : createdAt,
            )
        default:
            return nil
        }
    }

    private static func text(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct CheckSuite: Decodable {
    struct App: Decodable {
        let name: String
    }

    struct Run: Decodable {
        let workflow: App
    }

    let app: App?
    let workflowRun: Run?
}

private struct ReviewNode: Decodable {
    let author: Login?
    let state: String

    /// A comment-only review carries no verdict.
    var review: PullRequestReview? {
        guard let login = author?.login else { return nil }
        switch state {
        case "APPROVED": return PullRequestReview(login: login, verdict: .approved)
        case "CHANGES_REQUESTED": return PullRequestReview(login: login, verdict: .changesRequested)
        default: return nil
        }
    }
}

private struct RequestNode: Decodable {
    /// Null for a team or user this account cannot see.
    let requestedReviewer: Reviewer?
}

private struct Reviewer: Decodable {
    let login: String?
    let slug: String?

    var name: String? {
        login ?? slug
    }
}

private struct ThreadNode: Decodable {
    let id: String
    let isResolved: Bool
    let isOutdated: Bool
    let path: String
    let line: Int?
    let originalLine: Int?
    let subjectType: String?
    let comments: Nodes<ThreadComment>

    /// GitHub drops `line` once the code moved, so an outdated thread points at its original line.
    var thread: PullRequestThread {
        let comment = comments.nodes.first
        let isFileLevel = subjectType == "FILE"
        return PullRequestThread(
            id: id,
            path: path,
            line: isFileLevel ? nil : line ?? originalLine,
            isFileLevel: isFileLevel,
            author: comment?.author?.login,
            excerpt: comment.map { Self.firstLine(of: $0.bodyText) } ?? "",
            isOutdated: isOutdated,
            isByBot: comment?.author?.login == PullRequestQuery.botLogin,
            url: comment.flatMap { URL(string: $0.url) },
        )
    }

    private static func firstLine(of text: String) -> String {
        text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }
}

private struct ThreadComment: Decodable {
    let author: Login?
    let bodyText: String
    let url: String
}
